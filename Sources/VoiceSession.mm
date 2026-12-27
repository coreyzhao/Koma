#import "VoiceSession.h"
#include <onnxruntime_cxx_api.h>
#include <speak_lib.h>
#include <algorithm>
#include <numeric>
#include <optional>

struct WaveHeader {
    char riff[4] = {'R', 'I', 'F', 'F'};
    uint32_t size;
    char format[8] = {'W', 'A', 'V', 'E', 'f', 'm', 't', ' '};
    uint32_t formatLength = 16;
    uint16_t pcm = 1;
    uint16_t channels = 1;
    uint32_t sampleRate = 24000;
    uint32_t byteRate = sampleRate * sizeof(int16_t);
    uint16_t blockAlign = sizeof(int16_t);
    uint16_t bitsPerSample = 16;
    char data[4] = {'d', 'a', 't', 'a'};
    uint32_t bytes;

    explicit WaveHeader(size_t samples) : size(36 + samples * sizeof(int16_t)), bytes(size - 36) {}
};

static_assert(sizeof(WaveHeader) == 44);

@implementation VoiceSession {
    NSURL *_folder;
    NSDictionary<NSString *, NSNumber *> *_vocab;
    NSRegularExpression *_parts;
    Ort::Env _environment;
    std::optional<Ort::Session> _session;
}

- (instancetype)initWithFolder:(NSURL *)folder {
    self = [super init];
    if (!self) return nil;
    _folder = folder;
    NSData *data = [NSData dataWithContentsOfURL:[folder URLByAppendingPathComponent:@"tokens.json"]];
    if (!data) return nil;
    _vocab = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    _parts = [NSRegularExpression regularExpressionWithPattern:@"[^,.!?;:…]+|[,.!?;:…]" options:0 error:nil];
    if (!_vocab || !_parts) return nil;
    if (espeak_Initialize(AUDIO_OUTPUT_SYNCHRONOUS, 0, folder.fileSystemRepresentation, espeakINITIALIZE_DONT_EXIT) < 0) {
        return nil;
    }
    try {
        Ort::SessionOptions options;
        options.SetIntraOpNumThreads(4);
        options.AddConfigEntry("session.intra_op.allow_spinning", "0");
        auto path = [folder URLByAppendingPathComponent:@"kokoro.onnx"];
        _session.emplace(_environment, path.fileSystemRepresentation, options);
    } catch (const Ort::Exception &) {
        return nil;
    }
    return self;
}

- (NSString *)transcribe:(NSString *)text {
    NSMutableString *result = [NSMutableString string];
    for (NSTextCheckingResult *match in [_parts matchesInString:text options:0 range:NSMakeRange(0, text.length)]) {
        NSString *part = [text substringWithRange:match.range];
        if (part.length == 1 && [@",.!?;:…" containsString:part]) {
            [result appendString:part];
            continue;
        }
        const void *cursor = part.UTF8String;
        while (cursor && *static_cast<const char *>(cursor)) {
            const void *previous = cursor;
            const char *ipa = espeak_TextToPhonemes(&cursor, espeakCHARS_UTF8, espeakPHONEMES_IPA);
            if (!ipa || previous == cursor) break;
            if (!*ipa) continue;
            if (result.length) [result appendString:@" "];
            [result appendString:[NSString stringWithUTF8String:ipa]];
        }
    }
    return result;
}

- (NSData *)render:(NSArray<NSString *> *)lines
            voice:(NSString *)voice
            speed:(float)speed
           starts:(NSMutableArray<NSNumber *> *)starts {
    if (espeak_SetVoiceByName([voice hasPrefix:@"b"] ? "en" : "en-us") != EE_OK) return nil;
    std::vector<int64_t> tokens = {0};
    std::vector<size_t> offsets;
    for (NSString *line in lines) {
        if (!offsets.empty()) tokens.push_back(_vocab[@" "].longLongValue);
        offsets.push_back(tokens.size());
        NSString *ipa = [self transcribe:line];
        for (NSUInteger i = 0; i < ipa.length; ++i) {
            NSNumber *token = _vocab[[ipa substringWithRange:NSMakeRange(i, 1)]];
            if (token) tokens.push_back(token.longLongValue);
        }
    }
    if (tokens.size() < 2 || tokens.size() > 511) return nil;
    auto path = [_folder URLByAppendingPathComponent:[voice stringByAppendingString:@".bin"]];
    NSData *styles = [NSData dataWithContentsOfURL:path options:NSDataReadingMappedIfSafe error:nil];
    if (styles.length != 510 * 256 * sizeof(float)) return nil;
    float style[256];
    [styles getBytes:style range:NSMakeRange((tokens.size() - 2) * sizeof(style), sizeof(style))];
    tokens.push_back(0);

    try {
        auto memory = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
        const int64_t tokenShape[] = {1, static_cast<int64_t>(tokens.size())};
        const int64_t styleShape[] = {1, 256};
        const int64_t speedShape[] = {1};
        Ort::Value inputs[] = {
            Ort::Value::CreateTensor(memory, tokens.data(), tokens.size(), tokenShape, 2),
            Ort::Value::CreateTensor(memory, style, 256, styleShape, 2),
            Ort::Value::CreateTensor(memory, &speed, 1, speedShape, 1)
        };
        const char *names[] = {"tokens", "style", "speed"};
        const char *outputs[] = {"audio", "duration"};
        auto result = _session->Run(Ort::RunOptions{nullptr}, names, inputs, 3, outputs, 2);
        size_t count = result[0].GetTensorTypeAndShapeInfo().GetElementCount();
        if (!count || result[1].GetTensorTypeAndShapeInfo().GetElementCount() != tokens.size()) return nil;
        const auto *durations = result[1].GetTensorData<int64_t>();
        double frames = std::accumulate(durations, durations + tokens.size(), 0.0);
        if (frames <= 0) return nil;
        WaveHeader header(count);
        for (size_t offset : offsets) {
            double start = std::accumulate(durations, durations + offset, 0.0);
            [starts addObject:@(start * count / frames / header.sampleRate)];
        }
        const auto *audio = result[0].GetTensorData<float>();
        NSMutableData *wave = [NSMutableData dataWithLength:sizeof(header) + header.bytes];
        memcpy(wave.mutableBytes, &header, sizeof(header));
        auto *samples = reinterpret_cast<int16_t *>(static_cast<char *>(wave.mutableBytes) + sizeof(header));
        std::transform(audio, audio + count, samples, [](float x) { return std::clamp(x, -1.f, 1.f) * 32767; });
        return wave;
    } catch (const Ort::Exception &) {
        return nil;
    }
}

@end

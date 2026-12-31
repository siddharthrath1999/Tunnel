/* Tunnel engine C interface. Keep in sync with crates/tunnel-capi/src/lib.rs.
 * SPDX-License-Identifier: MPL-2.0 */
#ifndef TUNNEL_H
#define TUNNEL_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct TNDemuxer TNDemuxer;

typedef enum TNKind {
    TN_KIND_OTHER = 0,
    TN_KIND_VIDEO = 1,
    TN_KIND_AUDIO = 2,
    TN_KIND_SUBTITLE = 3,
    TN_KIND_ATTACHMENT = 4,       /* a file inside the container, e.g. a font */
} TNKind;

typedef struct TNStreamInfo {
    int32_t index;
    int32_t kind;                 /* TNKind */
    uint32_t codec;               /* four-character code, e.g. 'hvc1', 'ec-3'; 0 if unknown */
    char codec_name[32];
    int32_t time_base_num;
    int32_t time_base_den;
    int32_t profile;
    int32_t level;
    int32_t width;
    int32_t height;
    int32_t sar_num;
    int32_t sar_den;
    int32_t frame_rate_num;
    int32_t frame_rate_den;
    int32_t color_primaries;      /* ITU-T H.273 code points */
    int32_t color_transfer;
    int32_t color_matrix;
    int32_t color_range;          /* 0 unknown, 1 limited, 2 full */
    bool has_mastering_display;
    bool has_content_light;
    bool has_dolby_vision;
    bool is_default;
    bool is_forced;
    bool is_described;            /* the file marks it: someone says what can be seen */
    bool is_for_deaf;             /* subtitles that say what can be heard too */
    bool is_commentary;           /* someone talks over the film */
    uint8_t dv_profile;
    uint8_t dv_level;
    uint8_t dv_bl_signal_compatibility_id;
    uint8_t dv_rpu_present;
    uint8_t dv_el_present;
    uint8_t dv_bl_present;
    uint8_t dv_md_compression;
    uint8_t dv_source_profile;              /* the file's own profile when the engine converted it (7 to 8.1); 0 otherwise */
    uint8_t dv_source_bl_compatibility_id;
    uint8_t bit_depth;                      /* luma bits, from the stream's header or its decoder; 0 if unknown */
    bool decodable;                         /* the engine has a decoder for it: tn_audio_decoder, tn_video_decoder */
    bool interlaced;                        /* H.264 whose pictures may be made of two halves (TNPacket.fields) */
    int32_t reorder;                        /* H.264 and HEVC: how many pictures can be stored before one shown ahead of them */
    double mastering_primaries[6];   /* Rx, Ry, Gx, Gy, Bx, By (CIE 1931) */
    double mastering_white_point[2];
    double mastering_min_luminance;  /* cd/m2 */
    double mastering_max_luminance;
    uint32_t max_cll;
    uint32_t max_fall;
    int32_t sample_rate;
    int32_t channels;
    int32_t frame_size;
    uint64_t channel_mask;        /* FFmpeg/WAVE channel bits when the container says; 0 otherwise */
    char language[16];
    char title[64];
    uint32_t dv_config_box;      /* 'dvcC', 'dvvC' or 'dvwC'; 0 without Dolby Vision */
    uint8_t dv_config[24];       /* DOVIDecoderConfigurationRecord for that box */
    const uint8_t *extradata;     /* codec configuration; valid until tn_demuxer_close */
    int32_t extradata_size;
} TNStreamInfo;

/* Whether a picture may be made of two halves (every other line), each with its own moment, and
 * which half comes first. */
enum { TN_FIELDS_WHOLE = 0, TN_FIELDS_TOP_FIRST = 1, TN_FIELDS_BOTTOM_FIRST = 2 };

typedef struct TNPacket {
    int32_t stream_index;
    bool keyframe;
    int64_t pts;                  /* in the stream's time base; INT64_MIN when unknown */
    int64_t dts;
    int64_t duration;
    const uint8_t *data;          /* valid until the next read, seek or close */
    int32_t size;
    bool new_setup;               /* the stream's setup bytes, size or colours changed: ask for its
                                     TNStreamInfo again before describing this packet to Apple */
    uint8_t fields;               /* H.264: TN_FIELDS_* */
} TNPacket;

/* Returns 0 on success, a negative error code otherwise. */
int32_t tn_demuxer_open(const char *path, TNDemuxer **out);
/* The same for a file on a network drive or in the cloud: a thread of its own keeps `bytes` of it
   read ahead, and tries again for as long as reads fail. Opening waits up to `patience` seconds for
   bytes that are slow to come (25 at most once reads fail). Close it with tn_demuxer_close. */
int32_t tn_demuxer_open_ahead(const char *path, int64_t bytes, double patience, TNDemuxer **out);
void tn_demuxer_set_ahead(const TNDemuxer *demuxer, int64_t bytes);
/* Films at the end of a web link: a path that begins with https:// or http:// is read through these,
   given once before the first is opened. FFmpeg itself has no network. They're called from the
   engine's threads and may wait; a negative number is an error (-errno).
   `open` gives a handle and the film's size. `read` fills the whole buffer from `offset` on, from one
   thread at a time. `leave` may come at any time, also during a read: the film jumped, and what's
   still on its way for the old place isn't needed; or (`for_good`) every read ends at once.
   `close` comes last. */
void tn_set_link_reader(int32_t (*open)(const char *link, void **film, int64_t *size),
                        int32_t (*read)(void *film, int64_t offset, uint8_t *out, int32_t size),
                        void (*leave)(void *film, bool for_good),
                        void (*close)(void *film));
typedef struct {
    int64_t bytes;    /* in memory from where the player reads next */
    bool to_the_end;  /* all of the rest of the file is there */
    bool failing;     /* the last read failed: the drive gives nothing at the moment */
    bool gave_up;     /* what the film needed couldn't be read (not the end of it): seek, and read on */
    int64_t file_size;
} TNBuffered;
/* 0, or an error code for a file that isn't read ahead. */
int32_t tn_demuxer_buffered(const TNDemuxer *demuxer, TNBuffered *out);
void tn_demuxer_close(TNDemuxer *demuxer);
int32_t tn_demuxer_stream_count(const TNDemuxer *demuxer);
int32_t tn_demuxer_stream_info(const TNDemuxer *demuxer, int32_t index, TNStreamInfo *out);
double tn_demuxer_duration(const TNDemuxer *demuxer);

/* A chapter marker: start and end in seconds, and its name (empty if none). */
typedef struct TNChapter {
    double start;
    double end;
    char title[128];
} TNChapter;
int32_t tn_demuxer_chapter_count(const TNDemuxer *demuxer);
/* Returns 0 on success, a negative error code otherwise. */
int32_t tn_demuxer_chapter(const TNDemuxer *demuxer, int32_t index, TNChapter *out);
/* Returns 0 with a packet, 1 at the end of the file, a negative error code otherwise. */
int32_t tn_demuxer_read(TNDemuxer *demuxer, TNPacket *out);
/* Moves to the keyframe at or before `seconds`. */
int32_t tn_demuxer_seek(TNDemuxer *demuxer, double seconds);
/* When the pictures a player can begin at are (seconds, in order), by the file's own index: how many,
   with the first `capacity` of them in `out` (which may be null). 0 when the file has no index that
   reaches across the film. In MP4 these are the times they're decoded, a moment before they show.
   Moves the reader to the start. */
int32_t tn_demuxer_keyframes(TNDemuxer *demuxer, double *out, int32_t capacity);
/* Reads only `stream_index` from now on, plus the keyframes of the stream seeks go by (they say
   how far reading has got); other packets are skipped, and seeks stay as quick as before. For a
   second reader of one subtitle track. */
int32_t tn_demuxer_read_only(TNDemuxer *demuxer, int32_t stream_index);
/* For such a reader: from now on reads hand out only the packets of its stream that begin after
   `after` and no later than `to` (seconds), then the end, going straight to them by the file's own
   index. Returns 0, or a negative error code when the file doesn't list that stream (only Matroska
   does, and not every one). A plain seek ends it. */
int32_t tn_demuxer_seek_listed(TNDemuxer *demuxer, int32_t stream_index, double after, double to);

/* Subtitles (prototype 3): one track, drawn by libass or kept as pictures on
 * the disc (Blu-ray, DVD, TV, DivX), as a premultiplied BGRA image (blue,
 * green, red, alpha in memory) for an overlay above the video. Safe to use
 * from several threads. */
typedef struct TNSubtitles TNSubtitles;
typedef struct TNSubtitleImage {
    int32_t x, y, width, height;  /* where it goes, in frame pixels */
    int32_t pixel_width, pixel_height, stride; /* the picture's own size: a disc's is scaled to fit */
    bool changed;                 /* differs from the previous render */
    const uint8_t *pixels;        /* valid until the next render or size change */
} TNSubtitleImage;
/* Opens a subtitle stream: text (ASS or SRT) with the file's fonts, or pictures; 0 or a negative error. */
int32_t tn_subtitles_open(const TNDemuxer *demuxer, int32_t stream_index, TNSubtitles **out);
void tn_subtitles_close(TNSubtitles *subtitles);
/* A subtitle file the viewer has (SRT, WebVTT, ASS or SSA), as UTF-8 text ending in a zero byte. */
int32_t tn_subtitles_open_text(const char *text, TNSubtitles **out);
/* A file of picture subtitles beside a film (.sup, or .idx with its .sub): language `stream` of
   it, read whole. The film's picture is `width` x `height` pixels, each `pixel_shape` wide for
   its height. */
int32_t tn_subtitles_open_pictures(const char *path, int32_t stream, int32_t width, int32_t height,
                                   double pixel_shape, TNSubtitles **out);
/* How many lines the track holds, and their start and end times (seconds, the file's own time). */
int32_t tn_subtitles_cue_count(const TNSubtitles *subtitles);
size_t tn_subtitles_cue_times(const TNSubtitles *subtitles, double *out, size_t capacity);
/* Shows the lines at time x scale + offset_seconds (a sync to the speech). */
void tn_subtitles_set_timing(TNSubtitles *subtitles, double scale, double offset_seconds);
/* How plain subtitles (SRT, WebVTT, an MP4's) look. Styled subtitles keep the look their makers
   chose, and a disc's pictures come as they were made. */
typedef struct TNSubtitleLook {
    const char *font; /* a font family on this Mac, or NULL for Tunnel's own */
    bool bold;
    double scale;     /* 1.0 is Tunnel's own size */
    uint32_t colour;  /* 0xRRGGBB */
    int32_t edge;     /* 0 an outline, 1 a thick one, 2 a shadow, 3 nothing */
    double panel;     /* how solid the box behind the lines is, 0 (no box) to 1 */
    double height;    /* how far up the picture the lowest line stands, 0 to 1 */
} TNSubtitleLook;
void tn_subtitles_set_look(TNSubtitles *subtitles, const TNSubtitleLook *look);
/* The video's rectangle on screen in pixels, and the video's own size. */
void tn_subtitles_set_size(TNSubtitles *subtitles, int32_t frame_width, int32_t frame_height,
                           int32_t video_width, int32_t video_height);
void tn_subtitles_add_packet(TNSubtitles *subtitles, const TNPacket *packet);
/* The same for a packet a second reader fetched from just before a jump's target. */
void tn_subtitles_add_earlier_packet(TNSubtitles *subtitles, const TNPacket *packet);
/* Reading goes on somewhere else in the film. */
void tn_subtitles_jumped(TNSubtitles *subtitles);
/* 1 with `out` filled when subtitles are on screen at `time_ms`, 0 when none are. */
int32_t tn_subtitles_render(TNSubtitles *subtitles, int64_t time_ms, TNSubtitleImage *out);

/* Subtitle lines as plain text, for translating them (decision D35): from a
 * subtitle file, or read packet by packet from a film's own text subtitle
 * stream. Styling is dropped; words drawn twice are kept once. Use from one
 * thread at a time. */
typedef struct TNSubtitleLines TNSubtitleLines;
TNSubtitleLines *tn_subtitle_lines_new(void);
void tn_subtitle_lines_free(TNSubtitleLines *lines);
/* Every line of a subtitle file (SRT, WebVTT, ASS or SSA), as UTF-8 text ending in a zero byte. */
void tn_subtitle_lines_add_file(TNSubtitleLines *lines, const char *text);
/* Adds a packet from tn_demuxer_read if it belongs to text subtitle stream `stream_index`; 1 if it held a line. */
int32_t tn_subtitle_lines_add_packet(TNSubtitleLines *lines, const TNDemuxer *demuxer, int32_t stream_index,
                                     const TNPacket *packet);
/* How many lines, in time order. */
int32_t tn_subtitle_lines_count(TNSubtitleLines *lines);
/* Line `index`: start and end in seconds, and its text (UTF-8, rows split by \n), valid until the next call. */
const char *tn_subtitle_lines_get(TNSubtitleLines *lines, int32_t index, double *start, double *end);

/* Audio decoding (prototype 4): FFmpeg decodes what Apple can't take from these
 * containers (TrueHD, DTS, FLAC, Opus, Vorbis, Windows Media, PCM) to interleaved float. */
typedef struct TNAudioDecoder TNAudioDecoder;
typedef struct TNAudioFrame {
    const float *samples;         /* interleaved; valid until the next receive */
    int32_t frames;
    int32_t channels;
    int32_t sample_rate;
    uint64_t channel_mask;        /* FFmpeg/WAVE channel bits, in sample order */
    int64_t pts;                  /* in the stream's time base; INT64_MIN when unknown */
} TNAudioFrame;
int32_t tn_audio_decoder_open(const TNDemuxer *demuxer, int32_t stream_index, TNAudioDecoder **out);
void tn_audio_decoder_close(TNAudioDecoder *decoder);
/* Sends the packet tn_demuxer_read just returned; it must be from this decoder's stream. */
int32_t tn_audio_decoder_send(TNAudioDecoder *decoder, const TNDemuxer *demuxer);
/* 0 with a frame, 1 when another packet is needed, a negative error otherwise. */
int32_t tn_audio_decoder_receive(TNAudioDecoder *decoder, TNAudioFrame *out);
void tn_audio_decoder_flush(TNAudioDecoder *decoder);
/* 1 once the decoder has seen Dolby Atmos (TrueHD; decoded as its 7.1 bed). */
int32_t tn_audio_decoder_is_atmos(const TNAudioDecoder *decoder);

/* Picture decoding: FFmpeg decodes what Apple can't on this Mac (VP8, VP9, AV1 before the M3,
 * MPEG-2, MPEG-4, Windows Media, ProRes and more). Packets wait compressed until a frame is
 * asked for. */
typedef struct TNVideoDecoder TNVideoDecoder;
typedef struct TNVideoFrame {
    int64_t pts;                  /* in the stream's time base; INT64_MIN when unknown */
    int64_t duration;
    int32_t width;                /* always even */
    int32_t height;
    int32_t sar_num;              /* the pixels' shape; 0 when unknown */
    int32_t sar_den;
    int32_t color_primaries;      /* ITU-T H.273 code points; 2 when unspecified */
    int32_t color_transfer;
    int32_t color_matrix;
    bool full_range;
    uint8_t bit_depth;            /* 8, or 10 (at the top of 16 bits) */
    int32_t chroma;               /* 420, 422 or 444 */
    uint8_t fields;               /* TN_FIELDS_* */
} TNVideoFrame;
/* `single`: for one keyframe at a time (previews), so nothing is held back. */
int32_t tn_video_decoder_open(const TNDemuxer *demuxer, int32_t stream_index, bool single, TNVideoDecoder **out);
void tn_video_decoder_close(TNVideoDecoder *decoder);
/* Takes the packet tn_demuxer_read just returned, for later; it must be from this decoder's stream. */
int32_t tn_video_decoder_send(TNVideoDecoder *decoder, const TNDemuxer *demuxer);
/* How many packets wait to be decoded. */
int32_t tn_video_decoder_waiting(const TNVideoDecoder *decoder);
/* The film has no more packets: receive also hands out the last frames. */
void tn_video_decoder_finish(TNVideoDecoder *decoder);
/* Drops every packet and frame, after a jump. */
void tn_video_decoder_flush(TNVideoDecoder *decoder);
/* 0 with the next frame in display order, 1 when more packets are needed (or, after finish, when
 * the film is over), a negative error for a damaged packet: ask again for the frames after it. */
int32_t tn_video_decoder_receive(TNVideoDecoder *decoder, TNVideoFrame *out);
/* Copies the frame just received into two planes: brightness, then Cb and Cr in turn. The strides
 * and sizes are in bytes. */
int32_t tn_video_decoder_copy(const TNVideoDecoder *decoder, uint8_t *luma, size_t luma_stride, size_t luma_size,
                              uint8_t *chroma, size_t chroma_stride, size_t chroma_size);

/* Surround sound for a TV (AirPlay): Dolby Digital Plus made from 5.1 sound at 48 kHz, 1,536 samples of
 * left, right, centre, bass, back left and back right at a time, interleaved. The sound comes 256 samples
 * late: the encoder's own padding. The packet is good until the next call; null when it can't be made. */
typedef struct TNSurroundEncoder TNSurroundEncoder;
TNSurroundEncoder *tn_surround_encoder_open(int64_t bit_rate);
void tn_surround_encoder_close(TNSurroundEncoder *encoder);
const uint8_t *tn_surround_encoder_encode(TNSurroundEncoder *encoder, const float *samples, int32_t *size);

/* Dolby Digital Plus (prototype 4): the true layout and the Atmos flag, read
 * from a packet's frame headers, and a dec3 box saying the same for Apple. */
typedef struct TNEac3Info {
    uint32_t channels;
    uint64_t channel_mask;        /* FFmpeg/WAVE channel bits */
    int32_t sample_rate;
    bool atmos;                   /* Dolby Atmos (joint object coding) */
    uint8_t atmos_complexity;
    uint8_t dec3_size;
    uint8_t dec3[32];             /* EC3SpecificBox payload */
} TNEac3Info;
/* 1 with `out` filled when the packet is Dolby Digital Plus, 0 when it isn't. */
int32_t tn_eac3_describe(const uint8_t *data, int32_t size, TNEac3Info *out);

/* Analysis (prototype 7): finding the intro and credits a season shares, and
 * lining a downloaded subtitle up with the soundtrack's speech. */

/* Fingerprints mono 8 kHz audio: one value per 50 ms. Returns how many were
 * written; count / 400 is always enough room. `salt` differs per file. */
size_t tn_fingerprint(const float *samples, size_t count, uint32_t salt, uint32_t *out, size_t capacity);
typedef struct TNSegment {
    int32_t found;
    int32_t start;                /* in prints of 50 ms */
    int32_t length;
} TNSegment;
/* For each episode's fingerprints, the stretch it shares with the others. */
int32_t tn_season_shared(const uint32_t *const *prints, const size_t *lengths, size_t count,
                         size_t min_prints, size_t max_prints, TNSegment *out);

/* Speech or not, per 10 ms of mono 16 kHz audio fed in pieces. */
typedef struct TNSpeechDetector TNSpeechDetector;
TNSpeechDetector *tn_speech_detector_new(void);
void tn_speech_detector_push(TNSpeechDetector *detector, const float *samples, size_t count);
size_t tn_speech_detector_frames(const TNSpeechDetector *detector);
/* Writes the mask (1 = speech) for everything pushed so far; returns its length. */
size_t tn_speech_detector_finish(const TNSpeechDetector *detector, uint8_t *out, size_t capacity);
void tn_speech_detector_free(TNSpeechDetector *detector);

/* True time = time in the subtitle file × scale + offset (seconds). */
typedef struct TNAlignment {
    double scale;
    double offset;
    double score;                 /* correlation at the best fit, -1 to 1 */
    double runner_up;             /* the best any other frame-rate ratio reached */
} TNAlignment;
/* Lines cues (start, end pairs in seconds) up with a speech mask. */
int32_t tn_align_cues(const uint8_t *speech, size_t frames, const double *cues, size_t cue_count,
                      double max_offset, TNAlignment *out);

/* sizeof(TNStreamInfo) as Rust sees it; the app checks it matches. */
int32_t tn_stream_info_size(void);
int32_t tn_video_frame_size(void); /* the same for TNVideoFrame */

/* Copy text into `buffer` (always NUL-terminated); return the full length. */
int32_t tn_error_string(int32_t code, char *buffer, int32_t size);
int32_t tn_ffmpeg_license(char *buffer, int32_t size);

#ifdef __cplusplus
}
#endif

#endif /* TUNNEL_H */

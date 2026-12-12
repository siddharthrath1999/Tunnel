/* Tunnel engine C interface. Keep in sync with crates/tunnel-capi/src/lib.rs.
 * SPDX-License-Identifier: MPL-2.0 */
#ifndef TUNNEL_H
#define TUNNEL_H

#include <stdbool.h>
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
    uint8_t dv_profile;
    uint8_t dv_level;
    uint8_t dv_bl_signal_compatibility_id;
    uint8_t dv_rpu_present;
    uint8_t dv_el_present;
    uint8_t dv_bl_present;
    uint8_t dv_md_compression;
    uint8_t dv_source_profile;              /* the file's own profile when the engine converted it (7 to 8.1); 0 otherwise */
    uint8_t dv_source_bl_compatibility_id;
    double mastering_primaries[6];   /* Rx, Ry, Gx, Gy, Bx, By (CIE 1931) */
    double mastering_white_point[2];
    double mastering_min_luminance;  /* cd/m2 */
    double mastering_max_luminance;
    uint32_t max_cll;
    uint32_t max_fall;
    int32_t sample_rate;
    int32_t channels;
    int32_t frame_size;
    char language[16];
    char title[64];
    uint32_t dv_config_box;      /* 'dvcC', 'dvvC' or 'dvwC'; 0 without Dolby Vision */
    uint8_t dv_config[24];       /* DOVIDecoderConfigurationRecord for that box */
    const uint8_t *extradata;     /* codec configuration; valid until tn_demuxer_close */
    int32_t extradata_size;
} TNStreamInfo;

typedef struct TNPacket {
    int32_t stream_index;
    bool keyframe;
    int64_t pts;                  /* in the stream's time base; INT64_MIN when unknown */
    int64_t dts;
    int64_t duration;
    const uint8_t *data;          /* valid until the next read, seek or close */
    int32_t size;
} TNPacket;

/* Returns 0 on success, a negative error code otherwise. */
int32_t tn_demuxer_open(const char *path, TNDemuxer **out);
void tn_demuxer_close(TNDemuxer *demuxer);
int32_t tn_demuxer_stream_count(const TNDemuxer *demuxer);
int32_t tn_demuxer_stream_info(const TNDemuxer *demuxer, int32_t index, TNStreamInfo *out);
double tn_demuxer_duration(const TNDemuxer *demuxer);
/* Returns 0 with a packet, 1 at the end of the file, a negative error code otherwise. */
int32_t tn_demuxer_read(TNDemuxer *demuxer, TNPacket *out);
/* Moves to the keyframe at or before `seconds`. */
int32_t tn_demuxer_seek(TNDemuxer *demuxer, double seconds);

/* sizeof(TNStreamInfo) as Rust sees it; the app checks it matches. */
int32_t tn_stream_info_size(void);

/* Copy text into `buffer` (always NUL-terminated); return the full length. */
int32_t tn_error_string(int32_t code, char *buffer, int32_t size);
int32_t tn_ffmpeg_license(char *buffer, int32_t size);

#ifdef __cplusplus
}
#endif

#endif /* TUNNEL_H */

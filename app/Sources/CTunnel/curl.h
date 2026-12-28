// macOS's own libcurl, for films on FTP servers (decision D98). Swift can't call functions that take any number of
// arguments, as curl's are, so each kind of argument has a small one of its own here.
#include <curl/curl.h>

static inline CURLcode tn_curl_number(CURL *curl, CURLoption option, long value) { return curl_easy_setopt(curl, option, value); }
static inline CURLcode tn_curl_text(CURL *curl, CURLoption option, const char *value) { return curl_easy_setopt(curl, option, value); }
static inline CURLcode tn_curl_pointer(CURL *curl, CURLoption option, void *value) { return curl_easy_setopt(curl, option, value); }
static inline CURLcode tn_curl_place(CURL *curl, curl_off_t value) { return curl_easy_setopt(curl, CURLOPT_RESUME_FROM_LARGE, value); }
static inline CURLcode tn_curl_body(CURL *curl, curl_write_callback take, void *who) {
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, who);
    return curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, take);
}
static inline CURLcode tn_curl_replies(CURL *curl, curl_write_callback take, void *who) {
    curl_easy_setopt(curl, CURLOPT_HEADERDATA, who);
    return curl_easy_setopt(curl, CURLOPT_HEADERFUNCTION, take);
}
static inline CURLcode tn_curl_watch(CURL *curl, curl_xferinfo_callback look, void *who) {
    curl_easy_setopt(curl, CURLOPT_NOPROGRESS, 0L);
    curl_easy_setopt(curl, CURLOPT_XFERINFODATA, who);
    return curl_easy_setopt(curl, CURLOPT_XFERINFOFUNCTION, look);
}
static inline long tn_curl_said_number(CURL *curl, CURLINFO info) {
    long value = 0;
    curl_easy_getinfo(curl, info, &value);
    return value;
}
static inline double tn_curl_said_seconds(CURL *curl, CURLINFO info) {
    double value = 0;
    curl_easy_getinfo(curl, info, &value);
    return value;
}
static inline curl_off_t tn_curl_said_size(CURL *curl, CURLINFO info) {
    curl_off_t value = -1;
    curl_easy_getinfo(curl, info, &value);
    return value;
}
static inline const char *tn_curl_said_text(CURL *curl, CURLINFO info) {
    char *value = NULL;
    curl_easy_getinfo(curl, info, &value);
    return value;
}
/// The server's own certificate, as text ("Cert:-----BEGIN CERTIFICATE-----…"): the first of those it showed.
static inline const char *tn_curl_certificate(CURL *curl) {
    struct curl_certinfo *all = NULL;
    if (curl_easy_getinfo(curl, CURLINFO_CERTINFO, &all) != CURLE_OK || !all || all->num_of_certs < 1) return NULL;
    for (struct curl_slist *one = all->certinfo[0]; one; one = one->next)
        if (!strncmp(one->data, "Cert:", 5)) return one->data + 5;
    return NULL;
}

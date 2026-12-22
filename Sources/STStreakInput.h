#ifndef STARTOK_STREAK_INPUT_H
#define STARTOK_STREAK_INPUT_H
#include <stddef.h>
#include <stdbool.h>
#include <string.h>

// Local editor contract, not a claim about TikTok's server username rules.
static inline bool STNormalizeHandle(const char *input, char output[65]) {
    if (!input || !output) return false;
    if (*input == '@') ++input;
    size_t n = strlen(input);
    if (!n || n > 64) return false;
    for (size_t i=0; i<n; ++i) {
        unsigned char c=(unsigned char)input[i];
        if (c>='A' && c<='Z') c=(unsigned char)(c-'A'+'a');
        if (!((c>='a'&&c<='z')||(c>='0'&&c<='9')||c=='.'||c=='_')) return false;
        output[i]=(char)c;
    }
    output[n]=0; return true;
}
static inline bool STParseStreakCount(const char *input, unsigned *output) {
    if (!input || !output || !*input) return false;
    size_t n=strlen(input); if (n>6) return false;
    unsigned value=0;
    for (size_t i=0; i<n; ++i) { if (input[i]<'0'||input[i]>'9') return false; value=value*10+(unsigned)(input[i]-'0'); }
    *output=value; return true;
}
#endif

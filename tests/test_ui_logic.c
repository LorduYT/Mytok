#include "../Sources/WTLayout.h"
#include "../Sources/WTPrivacyState.h"
#include <assert.h>
#include <stdio.h>
#include "../Sources/STStreakInput.h"

int main(void) {
    assert(!WTIdleExpired(0, 1000, 0, false, false, false));
    assert(!WTIdleExpired(1, 1000, 0, false, false, false));
    assert(!WTIdleExpired(30, 129.999, 100, false, false, false));
    assert(WTIdleExpired(30, 130, 100, false, false, false));
    assert(WTIdleExpired(300, 400, 100, false, false, false));
    assert(!WTIdleExpired(30, 200, 100, true, false, false));
    assert(!WTIdleExpired(30, 200, 100, false, true, false));
    assert(!WTIdleExpired(30, 200, 100, false, false, true));
    assert(!WTIdleExpired(30, 100, 101, false, false, false));
    assert(!WTIdleExpired(30, NAN, 0, false, false, false));
    assert(!WTIdleExpired(30, INFINITY, 0, false, false, false));
    assert(!WTIdleExpired(30, 0, NAN, false, false, false));
    assert(WTContentHeight(83, 34) == 49);
    assert(WTContentHeight(49, 34) == 49);
    assert(WTContentHeight(30, 0) == 0);
    assert(WTContentHeight(NAN, 0) == 0);
    char username[65]; unsigned count=0;
    assert(STNormalizeHandle("@User.Name_42",username)); assert(strcmp(username,"user.name_42")==0);
    assert(STNormalizeHandle("plain",username)); assert(!STNormalizeHandle("",username));
    assert(!STNormalizeHandle("@@user",username)); assert(!STNormalizeHandle("user name",username));
    assert(!STNormalizeHandle("user/path",username)); assert(!STNormalizeHandle("user\\name",username));
    assert(!STNormalizeHandle("user\nname",username)); assert(!STNormalizeHandle("\xc3\xa9",username));
    char longest[66];memset(longest,'a',64);longest[64]=0;assert(STNormalizeHandle(longest,username));
    longest[64]='a';longest[65]=0;assert(!STNormalizeHandle(longest,username));
    assert(STParseStreakCount("0",&count) && count==0);assert(STParseStreakCount("999999",&count) && count==999999);
    assert(STParseStreakCount("000012",&count) && count==12);
    assert(!STParseStreakCount("1000000",&count));assert(!STParseStreakCount("-1",&count));
    assert(!STParseStreakCount("1.5",&count));assert(!STParseStreakCount("",&count));assert(!STParseStreakCount(" 1",&count));
    assert(!STParseStreakCount(NULL,&count));assert(!STParseStreakCount("1",NULL));
    unsigned cases = 0;
    for (unsigned w=280; w<1400; w+=7) for (unsigned h=44; h<130; h+=3) {
        double end=0;
        for (unsigned slot=0; slot<6; ++slot) {
            WTBox box=WTSlotBox(w,h,slot);
            assert(box.width>=44 && box.height>=44);
            assert(box.x>=end-0.000001 && box.x+box.width<=w);
            end=box.x+box.width; ++cases;
        }
    }
    assert(WTSlotBox(279,49,0).width==0);
    assert(WTSlotBox(390,49,6).width==0);
    printf("UI logic passed: privacy, streak input boundaries and %u navigation slots\n",cases);
    return 0;
}

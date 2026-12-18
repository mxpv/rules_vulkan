#include <cstdio>
#include <slang/slang.h>
#include <slang/slang-com-ptr.h>

int main() {
    Slang::ComPtr<slang::IGlobalSession> session;
    if (SLANG_FAILED(slang::createGlobalSession(session.writeRef()))) {
        std::fprintf(stderr, "Failed to create a Slang global session\n");
        return 1;
    }

    std::printf("Slang version: %s\n", session->getBuildTagString());
    return 0;
}

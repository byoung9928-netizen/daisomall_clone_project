package daiso.member.controller;

final class OAuthRedirectUri {
    private OAuthRedirectUri() {
    }

    static String forProvider(String provider) {
        String origin = System.getenv("DAISOMALL_PUBLIC_ORIGIN");
        if (origin == null || origin.isBlank()) {
            origin = "http://localhost:8080";
        }
        return origin.strip().replaceFirst("/+$", "")
                + "/daisomall/app/member/oauth/" + provider + "/callback";
    }
}

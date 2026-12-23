using System;
using System.Net;
using System.Net.Sockets;
namespace WorkspaceQuickBrowser {
    internal static class NetworkPolicy {
        internal static bool TryAddress(string input, out Uri url) {
            url = null;
            if (String.IsNullOrWhiteSpace(input)) return false;
            string candidate = input.Trim();
            if (candidate.Length > 8192 || input.IndexOfAny(new [] {'\r','\n','\t','\\','\0'}) >= 0) return false;
            if (candidate.IndexOf("://", StringComparison.Ordinal) < 0) candidate = "https://" + candidate;
            return IsPublicHttps(candidate, out url);
        }
        internal static bool IsPublicHttps(string raw, out Uri url) {
            url = null;
            try {
            Uri parsed;
            if (raw == null || raw.Length > 8192 || raw.IndexOfAny(new [] {'\r','\n','\t','\\','\0'}) >= 0 || !Uri.TryCreate(raw, UriKind.Absolute, out parsed) ||
                parsed.Scheme != Uri.UriSchemeHttps || parsed.Port != 443 || parsed.UserInfo.Length != 0 ||
                parsed.HostNameType != UriHostNameType.Dns || parsed.IsLoopback) return false;
            string host = parsed.IdnHost.TrimEnd('.').ToLowerInvariant();
            if (host.IndexOf('.') <= 0 || host.Length > 253 || host.EndsWith(".local") || host.EndsWith(".localhost") ||
                host.EndsWith(".internal") || host.EndsWith(".home") || host.EndsWith(".lan") ||
                host.EndsWith(".home.arpa") || host.EndsWith(".test") || host.EndsWith(".invalid")) return false;
            IPAddress ip;
            if (IPAddress.TryParse(host, out ip)) return false;
            string suffix = host.Substring(host.LastIndexOf('.') + 1);
            if (String.IsNullOrEmpty(suffix) || Char.IsDigit(suffix[0])) return false;
            for (int i=0; i<host.Length; i++) {
                char c=host[i];
                if (!(c>='a' && c<='z') && !(c>='0' && c<='9') && c!='.' && c!='-') return false;
            }
            url = parsed; return true;
            } catch (Exception) { return false; }
        }
        internal static bool IsSafeMethod(string method) {
            return String.Equals(method, "GET", StringComparison.OrdinalIgnoreCase) ||
                String.Equals(method, "HEAD", StringComparison.OrdinalIgnoreCase);
        }
        internal static bool IsPublicAddress(IPAddress ip) {
            if (ip == null || IPAddress.IsLoopback(ip)) return false;
            if (ip.IsIPv4MappedToIPv6) ip = ip.MapToIPv4();
            byte[] b = ip.GetAddressBytes();
            if (ip.AddressFamily == AddressFamily.InterNetwork) {
                return !(b[0] == 0 || b[0] == 10 || b[0] == 127 || b[0] >= 224 ||
                    (b[0]==100 && b[1]>=64 && b[1]<=127) || (b[0]==169 && b[1]==254) ||
                    (b[0]==172 && b[1]>=16 && b[1]<=31) ||
                    (b[0]==192 && (b[1]==168 || b[1]==0 || (b[1]==88 && b[2]==99))) ||
                    (b[0]==198 && (b[1]==18 || b[1]==19 || (b[1]==51 && b[2]==100))) ||
                    (b[0]==203 && b[1]==0 && b[2]==113));
            }
            if (ip.AddressFamily == AddressFamily.InterNetworkV6) {
                // Only ordinary global unicast, excluding documentation/special prefixes.
                return (b[0] & 0xe0) == 0x20 &&
                    !(b[0]==0x20 && b[1]==0x01 && b[2]==0x0d && b[3]==0xb8) &&
                    !(b[0]==0x20 && b[1]==0x02) && !(b[0]==0x20 && b[1]==0x01 && b[2]==0 && b[3]==0);
            }
            return false;
        }
    }
}

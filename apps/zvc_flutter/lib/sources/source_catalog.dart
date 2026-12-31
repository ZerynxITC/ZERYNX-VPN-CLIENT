import 'dart:convert';

class SourceDefinition {
  const SourceDefinition(this.id, this.url);
  final String id;
  final String url;
}

/// Curated public feeds and public Telegram preview pages.
/// Source content is untrusted and is always re-parsed and re-tested locally.
const publicSources = <SourceDefinition>[
  // Derafsh's periodically tested aggregate feed. It is still only a discovery input:
  // every endpoint must be verified on the user's own network before Smart Connect.
  SourceDefinition('derafsh-tested-feed', 'https://cdn.jsdelivr.net/gh/Mehinator/Derafsh@main/derafsh_sub.txt'),

  // Public GitHub subscription feeds used by the Derafsh collector.
  SourceDefinition('rzashakeri', 'https://raw.githubusercontent.com/rzashakeri/v2ray-configs/main/configs/all.txt'),
  SourceDefinition('mhcfp', 'https://raw.githubusercontent.com/mhcfpTopic/config/main/xray_final.txt'),
  SourceDefinition('mohammadbahemmat-tested', 'https://raw.githubusercontent.com/MohammadBahemmat/V2ray-Collector/main/Tested.txt'),
  SourceDefinition('mohammadbahemmat-vless', 'https://raw.githubusercontent.com/MohammadBahemmat/V2ray-Collector/main/servers/vless_servers.txt'),
  SourceDefinition('mohammadbahemmat-trojan', 'https://raw.githubusercontent.com/MohammadBahemmat/V2ray-Collector/main/servers/trojan_servers.txt'),
  SourceDefinition('barry-far-1', 'https://raw.githubusercontent.com/barry-far/V2ray-Config/main/Sub1.txt'),
  SourceDefinition('barry-far-2', 'https://raw.githubusercontent.com/barry-far/V2ray-Config/main/Sub2.txt'),
  SourceDefinition('barry-far-3', 'https://raw.githubusercontent.com/barry-far/V2ray-Config/main/Sub3.txt'),
  SourceDefinition('psg', 'https://raw.githubusercontent.com/itsyebekhe/PSG/main/config.txt'),
  SourceDefinition('solispirit-vless', 'https://raw.githubusercontent.com/SoliSpirit/v2ray-configs/main/Protocols/vless.txt'),
  SourceDefinition('solispirit-trojan', 'https://raw.githubusercontent.com/SoliSpirit/v2ray-configs/main/Protocols/trojan.txt'),
  SourceDefinition('solispirit-vmess', 'https://raw.githubusercontent.com/SoliSpirit/v2ray-configs/main/Protocols/vmess.txt'),
  SourceDefinition('solispirit-ss', 'https://raw.githubusercontent.com/SoliSpirit/v2ray-configs/main/Protocols/ss.txt'),
  SourceDefinition('solispirit-subscription', 'https://raw.githubusercontent.com/SoliSpirit/v2ray-configs/main/Subscriptions/Sub1.txt'),
  SourceDefinition('aliilapro', 'https://raw.githubusercontent.com/ALIILAPRO/v2rayNG-Config/main/sub.txt'),
  SourceDefinition('arshiacomplus', 'https://raw.githubusercontent.com/arshiacomplus/v2rayExtractor/refs/heads/main/mix/sub.html'),
  SourceDefinition('masir-sefid', 'https://raw.githubusercontent.com/masir-sefid/Sub/main/@Masir_Sefid.txt'),
  SourceDefinition('tgparse', 'https://raw.githubusercontent.com/Surfboardv2ray/TGParse/main/splitted/vless'),
  SourceDefinition('igareck-white', 'https://raw.githubusercontent.com/igareck/vpn-configs-for-russia/main/Vless-Reality-White-Lists-Rus-Mobile.txt'),
  SourceDefinition('igareck-black-mobile', 'https://raw.githubusercontent.com/igareck/vpn-configs-for-russia/main/BLACK_VLESS_RUS_mobile.txt'),
  SourceDefinition('igareck-black', 'https://raw.githubusercontent.com/igareck/vpn-configs-for-russia/main/BLACK_VLESS_RUS.txt'),
  SourceDefinition('igareck-shadowsocks', 'https://raw.githubusercontent.com/igareck/vpn-configs-for-russia/main/BLACK_SS+All_RUS.txt'),
  SourceDefinition('ermaozi', 'https://raw.githubusercontent.com/ermaozi/get_subscribe/main/subscribe/v2ray.txt'),
  SourceDefinition('patterniha', 'https://raw.githubusercontent.com/patterniha/Free-Configs/main/configs.txt'),
  SourceDefinition('4n0nymou3', 'https://raw.githubusercontent.com/4n0nymou3/multi-proxy-config-fetcher/main/configs/proxy_configs_tested.txt'),
  SourceDefinition('mahdibland', 'https://raw.githubusercontent.com/mahdibland/V2RayAggregator/master/sub/sub_merge.txt'),
  SourceDefinition('zikko', 'https://raw.githubusercontent.com/Z-ikko/ZikkO-Vpn-configs/main/sub/all.txt'),

  // Public Telegram channel previews tracked by Derafsh.
  SourceDefinition('telegram-daily-configs', 'https://t.me/s/Daily_Configs'),
  SourceDefinition('telegram-v2rayngn', 'https://t.me/s/V2rayNGn'),
  SourceDefinition('telegram-privatevpns', 'https://t.me/s/PrivateVPNs'),
  SourceDefinition('telegram-directvpn', 'https://t.me/s/DirectVPN'),
  SourceDefinition('telegram-mehrosaboran', 'https://t.me/s/mehrosaboran'),
  SourceDefinition('telegram-cook-vpn', 'https://t.me/s/Cook_Vpn'),
  SourceDefinition('telegram-filembad', 'https://t.me/s/filembad'),
  SourceDefinition('telegram-chillguy-vpn', 'https://t.me/s/chillguy_vpn'),
  SourceDefinition('telegram-express-freevpn', 'https://t.me/s/Express_freevpn'),
  SourceDefinition('telegram-i10vpn', 'https://t.me/s/i10VPN'),

  // Additional channels accepted by Derafsh's community moderation workflow.
  SourceDefinition('telegram-dailycfg', 'https://t.me/s/dailycfg'),
  SourceDefinition('telegram-fastkanfig', 'https://t.me/s/fastkanfig'),
  SourceDefinition('telegram-freakconfig', 'https://t.me/s/freakconfig'),
  SourceDefinition('telegram-marambashi', 'https://t.me/s/marambashi'),
  SourceDefinition('telegram-persianvpnhub', 'https://t.me/s/persianvpnhub'),
  SourceDefinition('telegram-taziyanteam', 'https://t.me/s/taziyanteam'),
  SourceDefinition('telegram-v2ray-alpha', 'https://t.me/s/v2ray_alpha'),
  SourceDefinition('telegram-v2ray-dalghak', 'https://t.me/s/v2ray_dalghak'),
  SourceDefinition('telegram-v2raybaaz', 'https://t.me/s/v2raybaaz'),
  SourceDefinition('telegram-v2rayngvpn', 'https://t.me/s/v2rayngvpn'),
  SourceDefinition('telegram-vpnine1', 'https://t.me/s/vpnine1'),

  // Community/developer channel; retained as a discovery source only if it posts share links.
  SourceDefinition('telegram-patt-channel', 'https://t.me/s/patt_channel_x'),
];

/// Reads Derafsh's public moderation manifest. Only accepted/active channel
/// handles are converted to Telegram preview URLs; rejected and pending
/// submissions are intentionally excluded.
List<SourceDefinition> parseDerafshChannelManifest(String jsonText) {
  try {
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map<String, dynamic>) return const [];
    final handles = <String>{};
    final accepted = decoded['accepted'];
    if (accepted is Map) {
      for (final key in accepted.keys) {
        if (key is String) handles.add(key);
      }
    }
    final activeSources = decoded['sources'];
    if (activeSources is List) {
      for (final item in activeSources) {
        if (item is String) handles.add(item);
      }
    }
    final rejected = decoded['rejected'];
    if (rejected is Map) {
      for (final key in rejected.keys) {
        if (key is String) handles.remove(key);
      }
    }
    final normalized = handles
        .map((handle) => handle.trim())
        .where((handle) => RegExp(r'^[A-Za-z0-9_]{5,32}$').hasMatch(handle))
        .map((handle) => handle.toLowerCase())
        .toSet()
        .toList()
      ..sort();
    return normalized
        .take(100)
        .map((handle) => SourceDefinition(
              'telegram-community-$handle',
              'https://t.me/s/$handle',
            ))
        .toList(growable: false);
  } catch (_) {
    return const [];
  }
}

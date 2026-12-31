class SourceDefinition {
  const SourceDefinition(this.id, this.url);
  final String id;
  final String url;
}

/// Public, community-maintained feeds. Their operators and endpoint contents
/// are untrusted; every result must be rechecked on the user's own network.
const publicSources = <SourceDefinition>[
  SourceDefinition('mhcfp', 'https://raw.githubusercontent.com/mhcfpTopic/config/main/xray_final.txt'),
  SourceDefinition('rzashakeri', 'https://raw.githubusercontent.com/rzashakeri/v2ray-configs/main/configs/all.txt'),
  SourceDefinition('barry-far-1', 'https://raw.githubusercontent.com/barry-far/V2ray-Config/main/Sub1.txt'),
  SourceDefinition('barry-far-2', 'https://raw.githubusercontent.com/barry-far/V2ray-Config/main/Sub2.txt'),
  SourceDefinition('barry-far-3', 'https://raw.githubusercontent.com/barry-far/V2ray-Config/main/Sub3.txt'),
  SourceDefinition('solispirit-vless', 'https://raw.githubusercontent.com/SoliSpirit/v2ray-configs/main/Protocols/vless.txt'),
  SourceDefinition('solispirit-vmess', 'https://raw.githubusercontent.com/SoliSpirit/v2ray-configs/main/Protocols/vmess.txt'),
  SourceDefinition('solispirit-trojan', 'https://raw.githubusercontent.com/SoliSpirit/v2ray-configs/main/Protocols/trojan.txt'),
  SourceDefinition('solispirit-ss', 'https://raw.githubusercontent.com/SoliSpirit/v2ray-configs/main/Protocols/ss.txt'),
  SourceDefinition('psg', 'https://raw.githubusercontent.com/itsyebekhe/PSG/main/config.txt'),
  SourceDefinition('aliilapro', 'https://raw.githubusercontent.com/ALIILAPRO/v2rayNG-Config/main/sub.txt'),
  SourceDefinition('tgparse', 'https://raw.githubusercontent.com/Surfboardv2ray/TGParse/main/splitted/vless'),
  SourceDefinition('4n0nymou3', 'https://raw.githubusercontent.com/4n0nymou3/multi-proxy-config-fetcher/main/configs/proxy_configs_tested.txt'),
  SourceDefinition('mohammadbahemmat', 'https://raw.githubusercontent.com/MohammadBahemmat/V2ray-Collector/main/Tested.txt'),
  SourceDefinition('mohammadbahemmat-vless', 'https://raw.githubusercontent.com/MohammadBahemmat/V2ray-Collector/main/servers/vless_servers.txt'),
  SourceDefinition('igareck-white', 'https://raw.githubusercontent.com/igareck/vpn-configs-for-russia/main/Vless-Reality-White-Lists-Rus-Mobile.txt'),
  SourceDefinition('igareck-black', 'https://raw.githubusercontent.com/igareck/vpn-configs-for-russia/main/BLACK_VLESS_RUS_mobile.txt'),
  SourceDefinition('ermaozi', 'https://raw.githubusercontent.com/ermaozi/get_subscribe/main/subscribe/v2ray.txt'),
  SourceDefinition('patterniha', 'https://raw.githubusercontent.com/patterniha/Free-Configs/main/configs.txt'),
  // Derafsh's maintained public subscription feed; candidates are still re-tested locally.
  SourceDefinition('derafsh-public-feed', 'https://cdn.jsdelivr.net/gh/Mehinator/Derafsh@main/derafsh_sub.txt'),
  SourceDefinition('mahdibland', 'https://raw.githubusercontent.com/mahdibland/V2RayAggregator/master/sub/sub_merge.txt'),
  SourceDefinition('zikko', 'https://raw.githubusercontent.com/Z-ikko/ZikkO-Vpn-configs/main/sub/all.txt'),
  SourceDefinition('telegram-daily', 'https://t.me/s/Daily_Configs'),
  SourceDefinition('telegram-v2rayng', 'https://t.me/s/V2rayNGn'),
  SourceDefinition('telegram-privatevpns', 'https://t.me/s/PrivateVPNs'),
  SourceDefinition('telegram-directvpn', 'https://t.me/s/DirectVPN'),
  SourceDefinition('telegram-cookvpn', 'https://t.me/s/Cook_Vpn'),
];

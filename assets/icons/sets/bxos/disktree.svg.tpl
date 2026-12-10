<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>disktree</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_cyan_hi }}"/><stop offset=".55" stop-color="{{ icon_cyan }}"/><stop offset="1" stop-color="{{ icon_cyan_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The window; one hard shadow, as Hype's slides. -->
    <rect x="76" y="92" width="360" height="328" rx="22" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="76" y="92" width="360" height="328" rx="22" fill="url(#bxd)" stroke="{{ icon_edge }}" stroke-width="3"/>
    <!-- The treemap: one block per folder, sized by what it holds, on an even
         gutter. -->
    <rect x="100" y="116" width="160" height="280" rx="14" fill="url(#main)"/>
    <rect x="124" y="140" width="72" height="14" rx="7" fill="{{ icon_shadow_soft }}" opacity=".35"/>
    <rect x="272" y="116" width="140" height="120" rx="14" fill="url(#bxp)"/>
    <rect x="272" y="248" width="64" height="148" rx="14" fill="{{ icon_edge }}"/>
    <rect x="348" y="328" width="64" height="68" rx="14" fill="{{ icon_ink }}"/>
    <!-- The block picked for removal, raised off the map. -->
    <rect x="348" y="248" width="64" height="68" rx="14" fill="{{ icon_shadow_soft }}" transform="translate(0 6)"/>
    <rect x="348" y="248" width="64" height="68" rx="14" fill="{{ icon_mark }}"/>
    <rect x="362" y="264" width="36" height="12" rx="6" fill="{{ icon_shadow_soft }}" opacity=".35"/>
  </g>
</g>
</svg>

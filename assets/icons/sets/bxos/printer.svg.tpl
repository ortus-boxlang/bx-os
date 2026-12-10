<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512"><g transform="translate(256.0 256.0) scale(0.92) translate(-256.0 -260.0)">
  <title>printer</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_cyan_hi }}"/><stop offset=".55" stop-color="{{ icon_cyan }}"/><stop offset="1" stop-color="{{ icon_mark_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The blank sheet feeding in. -->
    <rect x="156" y="84" width="200" height="140" rx="16" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="156" y="84" width="200" height="140" rx="16" fill="url(#bxp)"/>
    <!-- The body; one hard shadow, as Hype's slides. -->
    <rect x="72" y="172" width="368" height="172" rx="24" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="72" y="172" width="368" height="172" rx="24" fill="url(#bxd)" stroke="{{ icon_edge }}" stroke-width="3"/>
    <rect x="104" y="206" width="72" height="14" rx="7" fill="{{ icon_edge }}"/>
    <rect x="360" y="204" width="48" height="18" rx="9" fill="{{ icon_orange }}"/>
    <!-- The slot, and the printed page coming out of it. -->
    <rect x="124" y="268" width="264" height="24" rx="12" fill="{{ icon_shadow_soft }}"/>
    <rect x="148" y="280" width="216" height="148" rx="16" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="148" y="280" width="216" height="148" rx="16" fill="url(#main)"/>
    <rect x="176" y="316" width="112" height="14" rx="7" fill="{{ icon_shadow_soft }}" opacity=".35"/>
    <rect x="176" y="346" width="160" height="14" rx="7" fill="{{ icon_shadow_soft }}" opacity=".35"/>
    <rect x="176" y="376" width="136" height="14" rx="7" fill="{{ icon_shadow_soft }}" opacity=".35"/>
  </g>
</g>
</g></svg>

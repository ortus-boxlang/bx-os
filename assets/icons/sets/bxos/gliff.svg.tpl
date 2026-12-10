<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>gliff</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_mark_hi }}"/><stop offset=".55" stop-color="{{ icon_mark }}"/><stop offset="1" stop-color="{{ icon_yellow_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The stand. -->
    <rect x="236" y="330" width="40" height="64" fill="{{ icon_shadow_soft }}" transform="translate(0 6)"/>
    <rect x="236" y="330" width="40" height="64" fill="url(#bxp)"/>
    <rect x="164" y="382" width="184" height="28" rx="14" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="164" y="382" width="184" height="28" rx="14" fill="url(#bxp)"/>
    <!-- The screen; one hard shadow, as Hype's slides. -->
    <rect x="76" y="96" width="360" height="248" rx="22" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="76" y="96" width="360" height="248" rx="22" fill="url(#main)"/>
    <!-- The pointer driving it from another machine, raised off the screen. -->
    <path d="M222 140V286L258 252L284 306L316 291L290 238H340Z" fill="{{ icon_shadow_soft }}" stroke="{{ icon_shadow_soft }}" stroke-width="16" stroke-linejoin="round" transform="translate(0 8)"/>
    <path d="M222 140V286L258 252L284 306L316 291L290 238H340Z" fill="url(#bxp)" stroke="{{ icon_paper }}" stroke-width="16" stroke-linejoin="round"/>
  </g>
</g>
</svg>

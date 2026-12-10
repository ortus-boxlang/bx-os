<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 512 512" width="512" height="512" role="img" aria-label="omasnap">
<!-- BxOS Tiles icon set. Copyright Ortus Solutions and Luis Majano. Apache License 2.0. -->
<title>omasnap</title>
<defs>
<linearGradient id="bxt-f" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}" stop-opacity=".86"/><stop offset="1" stop-color="{{ icon_body }}" stop-opacity=".94"/></linearGradient>
<linearGradient id="bxt-g" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff" stop-opacity=".34"/><stop offset=".5" stop-color="#fff" stop-opacity=".06"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>
<filter id="bxt-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="10" stdDeviation="12" flood-color="{{ icon_shadow }}" flood-opacity=".42"/></filter>
</defs>
<g filter="url(#bxt-sh)"><rect x="24" y="24" width="464" height="464" rx="104" fill="url(#bxt-f)"/></g>
<rect x="24" y="24" width="464" height="232" rx="104" fill="url(#bxt-g)"/>
<rect x="25" y="25" width="462" height="462" rx="103" fill="none" stroke="#fff" stroke-opacity=".28" stroke-width="2"/>
<svg x="105" y="105" width="302" height="302" viewBox="0 0 512 512">
  <title>omasnap</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_red_hi }}"/><stop offset=".55" stop-color="{{ icon_red }}"/><stop offset="1" stop-color="{{ icon_yellow_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    <linearGradient id="snap" x1="0" y1="0" x2="1" y2="1">
      <stop stop-color="{{ icon_red }}"/>
      <stop offset="1" stop-color="{{ icon_red_hi }}"/>
    </linearGradient>
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.2) translate(-256 -258)">
    <!-- The screen; one hard shadow, as Hype's slides. -->
    <rect x="104" y="140" width="124" height="16" rx="8" fill="{{ icon_ink }}"/>
    <rect x="104" y="172" width="80" height="16" rx="8" fill="{{ icon_ink }}" opacity=".55"/>
    <!-- The selected region, lifted off the screen. -->
    <rect x="196" y="204" width="208" height="176" rx="16" fill="{{ icon_shadow_soft }}" transform="translate(0 8)"/>
    <rect x="196" y="204" width="208" height="176" rx="16" fill="url(#snap)"/>
    <rect x="222" y="334" width="96" height="14" rx="7" fill="{{ icon_shadow_soft }}" opacity=".35"/>
    <!-- Crop corners around it. -->
    <path d="M172 228V200Q172 180 192 180H220M380 180H408Q428 180 428 200V228M428 356V384Q428 404 408 404H380M220 404H192Q172 404 172 384V356" fill="none" stroke="{{ icon_cyan }}" stroke-width="14" stroke-linecap="round"/>
    <!-- Annotation arrow pointing into the snap. -->
    <path d="M112 236L262 300M262 300L210 302M262 300L236 256" fill="none" stroke="{{ icon_shadow_soft }}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 6)"/>
    <path d="M112 236L262 300M262 300L210 302M262 300L236 256" fill="none" stroke="{{ icon_orange }}" stroke-width="20" stroke-linecap="round" stroke-linejoin="round"/>
  </g>
</g>
</svg>
</svg>

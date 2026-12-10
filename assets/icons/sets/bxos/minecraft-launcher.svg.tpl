<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>minecraft-launcher</title>
  <defs><linearGradient id="main" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_green_hi }}"/><stop offset=".55" stop-color="{{ icon_green }}"/><stop offset="1" stop-color="{{ icon_green_lo }}"/></linearGradient><linearGradient id="bxp" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#fff"/><stop offset="1" stop-color="{{ icon_paper }}"/></linearGradient><linearGradient id="bxd" x1="0" y1="0" x2="0" y2="1"><stop stop-color="{{ icon_body_hi }}"/><stop offset="1" stop-color="{{ icon_ink }}"/></linearGradient><filter id="bxos-sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="6.0" stdDeviation="8.0" flood-color="#000" flood-opacity=".38"/></filter>
    
  </defs>
<g filter="url(#bxos-sh)">
  <g transform="translate(256 256) scale(1.2) translate(-256 -256)">
    <!-- The block; one hard shadow, as Hype's slides. -->
    <polygon points="256,82 406,168 406,342 256,428 106,342 106,168" fill="{{ icon_shadow_soft }}" transform="translate(0 10)"/>
    <!-- Earth faces. -->
    <polygon points="106,168 256,254 256,428 106,342" fill="url(#main)"/>
    <polygon points="256,254 406,168 406,342 256,428" fill="url(#main)"/>
    <polygon points="256,254 406,168 406,342 256,428" fill="{{ icon_shadow_soft }}" opacity=".32"/>
    <!-- Grass top and jagged overhang. -->
    <polygon points="256,82 406,168 256,254 106,168" fill="{{ icon_mark }}"/>
    <path d="M106 168L256 254V292L224 274V258L192 240V268L158 248V224L132 209V230L106 215Z" fill="{{ icon_mark }}" opacity=".88"/>
    <path d="M256 254L406 168V214L378 230V209L346 227V254L314 272V248L284 265V290L256 306Z" fill="{{ icon_mark }}" opacity=".68"/>
  </g>
</g>
</svg>

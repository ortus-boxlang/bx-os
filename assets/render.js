// Renders every SVG in assets/ to PNG (icon 256, logo 720x200). Usage: node assets/render.js [icons]
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
(async () => {
	const b = await chromium.launch();
	const jobs = [['logo', 720, 200]];
	const iconsOnly = process.argv[2] === 'icons';   // node assets/render.js icons: only the app icon PNGs
	for (const [name, w, h] of (iconsOnly ? [] : jobs)) {
		const p = await b.newPage({ viewport: { width: w, height: h } });
		await p.goto('file://' + path.resolve(__dirname, name + '.svg'));
		const jpg = ['wallpapers/box', 'wallpapers/grid', 'wallpapers/aurora'].includes(name);
		await p.screenshot(jpg ? { path: path.resolve(__dirname, name + '.jpg'), type: 'jpeg', quality: 92 } : { path: path.resolve(__dirname, name + '.png'), omitBackground: !name.startsWith('wallpapers') });
		await p.close();
	}
	// The app icon: transparent PNGs, the simplified drawing up to 48 px and the laptop from 64 px (the same SVG rendered at each size by the browser).
	fs.mkdirSync(path.resolve(__dirname, 'icons'), { recursive: true });
	for (const size of [16, 24, 32, 48, 64, 128, 256]) {
		const src = size <= 48 ? 'icons/bxos-small.svg' : 'icons/bxos.svg';
		const p = await b.newPage({ viewport: { width: size, height: size } });
		const data = fs.readFileSync(path.resolve(__dirname, src)).toString('base64');
		await p.setContent(`<body style="margin:0;background:transparent"><img id="i" src="data:image/svg+xml;base64,${data}" width="${size}" height="${size}" style="display:block"></body>`);
		await p.waitForFunction(() => document.getElementById('i').complete);
		await p.screenshot({ path: path.resolve(__dirname, `icons/${size}.png`), omitBackground: true });
		await p.close();
	}
	// The bar plates (assets/icons/plates/*.svg): 128 px PNGs next to the SVGs.
	for (const name of ['bxos-menu', 'bxos-grid']) {
		const p = await b.newPage({ viewport: { width: 128, height: 128 } });
		const data = fs.readFileSync(path.resolve(__dirname, `icons/plates/${name}.svg`)).toString('base64');
		await p.setContent(`<body style="margin:0;background:transparent"><img id="i" src="data:image/svg+xml;base64,${data}" width="128" height="128" style="display:block"></body>`);
		await p.waitForFunction(() => document.getElementById('i').complete);
		await p.screenshot({ path: path.resolve(__dirname, `icons/plates/${name}.png`), omitBackground: true });
		await p.close();
	}
	await b.close();
})();

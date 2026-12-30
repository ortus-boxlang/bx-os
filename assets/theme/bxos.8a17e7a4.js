// BxOS theme helpers for bxos.ai.
// Turns a paragraph that only holds a picture or a clip into a figure with its alt text as the caption,
// so a Markdown image needs no HTML to get a caption under it.
document.addEventListener( "DOMContentLoaded", function () {
	var content = document.querySelector( ".page-content" );
	if ( !content ) {
		return;
	}
	content.querySelectorAll( "p > img:only-child" ).forEach( function ( image ) {
		var paragraph = image.parentElement;
		if ( paragraph.textContent.trim() !== "" || !image.alt ) {
			return;
		}
		var figure = document.createElement( "figure" );
		var caption = document.createElement( "figcaption" );
		caption.textContent = image.alt;
		paragraph.replaceWith( figure );
		figure.appendChild( image );
		figure.appendChild( caption );
	} );
} );

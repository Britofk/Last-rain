shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;
// Riscos de chuva. Dentro de casa eles não aparecem por cima do cômodo aberto.

global uniform vec3 ceu_agora;
global uniform vec3 para_camera;
global uniform vec4 interior;
global uniform float dentro;
global uniform float piso;
varying vec3 no_mundo;

void vertex() {
	no_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (dentro > 0.5) { // o que este risco cobre na tela, no chão e no alto da parede
		vec2 chao = no_mundo.xz - para_camera.xz * ((no_mundo.y - piso) / para_camera.y);
		vec2 alto = no_mundo.xz - para_camera.xz * ((no_mundo.y - piso - 2.4) / para_camera.y);
		if ((all(greaterThan(chao, interior.xy)) && all(lessThan(chao, interior.zw))) || (all(greaterThan(alto, interior.xy)) && all(lessThan(alto, interior.zw)))) discard;
	}
	ALBEDO = vec3(0.72, 0.8, 0.84) * max(ceu_agora, vec3(0.3));
	ALPHA = 0.3;
}

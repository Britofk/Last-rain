shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://jogo/cena/luz.gdshaderinc"

global uniform vec3 alvo;
global uniform vec3 para_camera;
global uniform float dentro;

uniform sampler2D mapa : source_color, hint_default_white, filter_linear_mipmap;
/// Itens têm a cor nos vértices; corpos, na textura.
uniform bool cor_nos_vertices = false;
instance uniform vec3 tinta = vec3(1.0);
instance uniform vec3 brilho = vec3(0.0);
/// 0 some, 1 aparece por inteiro.
instance uniform float vista = 1.0;

void fragment() {
	if (vista < 0.99 && trama(FRAGCOORD.xy) >= vista) discard;
	if (!IN_SHADOW_PASS && dentro < 0.5) { // quem está numa laje some junto com ela, onde ela taparia o jogador (ver cenario.gdshaderinc)
		vec3 d = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - alvo;
		float raio = length(d - para_camera * dot(d, para_camera));
		if (d.y > 1.8 && dot(d.xz, vec2(0.70710678)) > 0.25 && raio < 2.3 && trama(FRAGCOORD.xy) > mix(0.14, 1.0, smoothstep(1.5, 2.3, raio))) discard;
	}
	vec3 cor = texture(mapa, UV).rgb * tinta;
	if (cor_nos_vertices) cor *= pow(COLOR.rgb, vec3(2.2));
	ALBEDO = cor;
	ROUGHNESS = 1.0;
	EMISSION = luz_do_ceu(cor, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) + brilho;
}

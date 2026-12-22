shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://jogo/cena/luz.gdshaderinc"

uniform sampler2D mapa : source_color, hint_default_white, filter_linear_mipmap;
/// Itens têm a cor nos vértices; corpos, na textura.
uniform bool cor_nos_vertices = false;
instance uniform vec3 tinta = vec3(1.0);
instance uniform vec3 brilho = vec3(0.0);
/// 0 some, 1 aparece por inteiro.
instance uniform float vista = 1.0;

void fragment() {
	if (vista < 0.99 && trama(FRAGCOORD.xy) >= vista) discard;
	vec3 cor = texture(mapa, UV).rgb * tinta;
	if (cor_nos_vertices) cor *= pow(COLOR.rgb, vec3(2.2));
	ALBEDO = cor;
	ROUGHNESS = 1.0;
	EMISSION = luz_do_ceu(cor, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) + brilho;
}

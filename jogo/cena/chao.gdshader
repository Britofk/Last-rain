shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Grama, terra, asfalto e pisos se misturam pelas máscaras tiradas do mapa.
#include "res://jogo/cena/luz.gdshaderinc"

global uniform float tempo;
global uniform float molhado;
uniform vec2 tamanho;
uniform sampler2D mascara : filter_linear, repeat_disable; // terra, asfalto, -, água
uniform sampler2D pisos : filter_linear, repeat_disable; // calçada
uniform sampler2D casa : filter_nearest, repeat_disable; // meio bloco por ponto, sem mistura: 0 fora, 0,5 assoalho, 1 ladrilho
uniform sampler2D t_cimento : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D t_grama : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D t_terra : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D t_asfalto : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D t_piso : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 grama : source_color = vec3(0.4, 0.455, 0.247);
uniform vec3 seca : source_color = vec3(0.541, 0.518, 0.314);
uniform vec3 barro : source_color = vec3(0.561, 0.455, 0.325);
uniform vec3 asfalto : source_color = vec3(0.353, 0.365, 0.376);
uniform vec3 assoalho : source_color = vec3(0.663, 0.475, 0.31);
uniform vec3 lama : source_color = vec3(0.302, 0.259, 0.196);

/// Claridade média das texturas.
const float MEDIA = 0.578;
varying vec3 no_mundo;

/// Anéis das gotas: cada quadrado do chão tem a sua, em horas diferentes.
float gotas(vec2 p) {
	float s = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 q = p * 2.3 + float(i) * 7.31, c = floor(q);
		float a = fract(sin(dot(c, vec2(12.99, 78.23)) + float(i)) * 43758.5);
		float t = fract(tempo * 1.3 + a), vez = floor(tempo * 1.3 + a);
		vec2 onde = 0.3 + 0.4 * fract(sin(vec2(a, a + 0.37) * 91.7 + vez * 3.1) * 437.5);
		float d = length(fract(q) - onde);
		s += (1.0 - smoothstep(0.0, 0.05, abs(d - t * 0.26))) * (1.0 - t);
	}
	return s;
}

void vertex() {
	no_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = no_mundo.xz;
#ifdef POR_BLOCO // andar de cima: a cor do vértice diz o que é: vermelho assoalho, verde ladrilho, azul a beira da laje
	vec4 w = vec4(0.0);
	float de_casa = COLOR.g > 0.5 ? 1.0 : 0.5;
#else
	vec4 w = texture(mascara, p / tamanho);
	float de_casa = texture(casa, p / tamanho).r;
#endif
	float n = (texture(t_terra, p * 0.13).g + texture(t_terra, p.yx * 0.31).g) / MEDIA - 2.0;
	float grande = texture(t_grama, p * 0.021).g / MEDIA + texture(t_grama, p.yx * 0.047 + 0.3).g / MEDIA - 2.0;
	vec3 cor = mix(grama, seca, clamp(0.35 + grande * 1.6, 0.0, 0.85)) * texture(t_grama, p * 0.42).rgb / MEDIA;
	vec3 terra = barro * texture(t_terra, p * 0.36).rgb / MEDIA;
	cor = mix(cor, terra, smoothstep(0.34, 0.62, w.r + n * 0.35));
	cor = mix(cor, lama * texture(t_terra, p * 0.5).rgb / MEDIA, smoothstep(0.02, 0.3, w.a + n * 0.12));
	float beira = w.g + n * 0.16;
	cor = mix(cor, terra * 0.8, smoothstep(0.18, 0.4, beira) * 0.8);
	cor = mix(cor, asfalto * texture(t_asfalto, p * 0.3).rgb / MEDIA * (0.94 + grande * 0.4), smoothstep(0.4, 0.5, beira));
#ifdef POR_BLOCO
	vec4 w2 = vec4(0.0);
#else
	vec4 w2 = texture(pisos, p / tamanho);
#endif
	// Calçada em placas de 2 m, com junta e um tom por placa.
	vec2 placa = p / 2.0, junta = abs(fract(placa) - 0.5);
	float tom = fract(sin(dot(floor(placa), vec2(12.99, 78.23))) * 43758.5);
	vec3 cimento = vec3(0.42, 0.41, 0.375) * (0.9 + tom * 0.16) * texture(t_cimento, p * 0.5).rgb / MEDIA * (0.95 + n * 0.12);
	cimento *= 1.0 - 0.4 * smoothstep(0.484, 0.495, max(junta.x, junta.y));
	cor = mix(cor, cimento, smoothstep(0.46, 0.54, w2.r));
	cor = mix(cor, assoalho * texture(t_piso, p.yx * 0.45).rgb / MEDIA, step(0.25, de_casa));
	vec2 az = p * 2.0, rejunte = abs(fract(az) - 0.5);
	vec3 azulejo = mix(vec3(0.66, 0.68, 0.65), vec3(0.26, 0.34, 0.35), mod(floor(az.x) + floor(az.y), 2.0)) * (0.97 + n * 0.05);
	azulejo *= 1.0 - 0.3 * smoothstep(0.47, 0.49, max(rejunte.x, rejunte.y));
	cor = mix(cor, azulejo, step(0.75, de_casa));
	// Chuva: o chão de fora escurece e recebe os pingos.
	float fora = molhado * (1.0 - step(0.25, de_casa));
	float duro = max(smoothstep(0.4, 0.5, beira), smoothstep(0.46, 0.54, w2.r));
	cor *= 1.0 - fora * mix(0.22, 0.38, duro);
	cor += vec3(0.55, 0.6, 0.62) * gotas(p) * fora * mix(0.05, 0.2, duro);
#ifdef POR_BLOCO
	if (COLOR.b > 0.5) cor = vec3(0.42, 0.39, 0.34) * (0.95 + n * 0.1);
#endif
	ALBEDO = cor;
	ROUGHNESS = 1.0;
	EMISSION = luz_do_ceu(cor, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

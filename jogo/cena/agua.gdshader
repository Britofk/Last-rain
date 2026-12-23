shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;
// Ondas que correm em dois sentidos, reflexo do sol e espuma na margem.

global uniform float tempo;
global uniform vec3 ceu_agora;
global uniform float molhado;
uniform vec2 tamanho;
uniform vec3 meio;
uniform sampler2D mascara : filter_linear, repeat_disable;
uniform sampler2D ondas : repeat_enable, filter_linear_mipmap;
uniform vec3 rasa : source_color = vec3(0.373, 0.541, 0.486);
uniform vec3 funda : source_color = vec3(0.122, 0.278, 0.302);
uniform vec3 ceu : source_color = vec3(0.663, 0.753, 0.761);
varying vec3 no_mundo;

void vertex() {
	no_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = no_mundo.xz;
	float a = texture(mascara, p / tamanho).a;
	if (a < 0.03) discard;
	vec3 o1 = texture(ondas, p * 0.16 + tempo * vec2(0.018, 0.011)).xyz, o2 = texture(ondas, p.yx * 0.31 - tempo * vec2(0.014, 0.021)).xyz;
	vec2 o = (o1.xy + o2.xy) - 1.0;
	vec3 n = normalize(vec3(o.x * 0.9, 1.0, o.y * 0.9));
	float fundura = smoothstep(0.3, 1.0, a + o.x * 0.08);
	vec3 cor = mix(rasa, funda, fundura);
	cor = mix(cor, ceu, clamp(0.16 + (o.x + o.y) * 0.55, 0.0, 0.6));
	cor += vec3(1.0, 0.95, 0.82) * pow(max(dot(n, meio), 0.0), 220.0) * 0.9 * (1.0 - molhado);
	float margem = 1.0 - smoothstep(0.0, 0.3, abs(a - 0.46 - 0.07 * sin(tempo * 0.9 + p.x * 0.8 + p.y * 0.6)));
	float espuma = smoothstep(0.5, 1.0, margem * (0.15 + o1.x * 0.9 + o2.y * 0.55));
	ALBEDO = mix(cor, vec3(0.80, 0.84, 0.80), espuma * 0.5) * ceu_agora;
	ALPHA = max(mix(0.5, 0.93, fundura), espuma * 0.6);
}

// Material do cenário. As opções chegam como #define (ver materiais.gd).
// - ALTA: peças entre a câmera e o jogador viram uma trama.
// - CASA: com o jogador dentro, as paredes entre ele e a câmera baixam. UV e UV2.x dizem de que parede é a peça.
// - FOLHA: a folha de uma porta aberta também vira trama quando fica na frente dele.
// - COPA: planta que tapa a construção em que o jogador está some.
// - VENTO: a peça balança mais no alto do que na base.
#include "res://jogo/cena/luz.gdshaderinc"

global uniform float tempo;
global uniform vec3 alvo;
global uniform vec3 para_camera;
global uniform vec4 interior;
global uniform float dentro;
/// Altura do piso que se vê: 0 no térreo, 2,7 no andar de cima.
global uniform float piso;

#ifdef MAPA
uniform sampler2D mapa : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
#endif
#ifdef RELEVO
uniform sampler2D relevo : repeat_enable, filter_linear_mipmap_anisotropic;
#endif

varying vec3 no_mundo;
#ifdef CASA
varying float corte;
varying float na_casa;
#endif

void vertex() {
	vec3 normal_mundo = mat3(MODEL_MATRIX) * NORMAL;
#ifdef VENTO
	{
		vec3 base = MODEL_MATRIX[3].xyz, origem = VERTEX;
		float h = max(0.0, VERTEX.y), fase = base.x * 0.35 + base.z * 0.27;
		float rajada = 0.6 + 0.4 * sin(tempo * 0.37 + fase * 0.4);
		VERTEX.x += (sin(tempo * 1.25 + fase) + 0.45 * sin(tempo * 2.7 + fase * 1.7)) * VENTO * h * h * rajada;
		VERTEX.z += sin(tempo * 1.05 + fase * 1.3) * VENTO * 0.6 * h * h * rajada;
#ifdef TREMOR
		VERTEX += sin(tempo * vec3(3.1, 3.7, 2.9) + origem.zxy * 4.0 + fase) * TREMOR;
#endif
#ifdef AMASSA
		VERTEX.y *= 1.0 - 0.75 * (1.0 - smoothstep(0.25, 0.8, length((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - alvo.xz)));
#endif
#ifdef ABRE
		float perto = 1.0 - smoothstep(0.2, 1.1, length((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - alvo.xz));
		VERTEX.xz += normalize(VERTEX.xz + 0.001) * perto * 0.16;
		VERTEX.y *= 1.0 - 0.22 * perto;
#endif
	}
#endif
	no_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef CASA
	na_casa = dentro > 0.5 && all(greaterThan(UV, interior.xy)) && all(lessThan(UV, interior.zw)) ? 1.0 : 0.0;
	corte = na_casa > 0.5 && (UV2.x < 0.5 ? UV.y > alvo.z : UV.x > alvo.x) ? 1.0 : 0.0;
#endif
#ifdef POR_METRO
	vec3 n = abs(normal_mundo);
	UV = (n.y > 0.6 ? no_mundo.xz : n.x > n.z ? no_mundo.zy : no_mundo.xy) * POR_METRO;
#endif
}

void fragment() {
	vec3 cor = pow(COLOR.rgb, vec3(2.2));
#ifdef VIRADA // imagem com a origem embaixo
	vec2 uv = vec2(UV.x, -UV.y);
#else
	vec2 uv = UV;
#endif
#ifdef MAPA
	vec4 tinta = texture(mapa, uv);
#ifdef CORTE_ALFA
	if (tinta.a < CORTE_ALFA) discard;
#endif
	cor *= tinta.rgb;
#endif
#ifdef ALTA
	bool cortada = false;
	if (!IN_SHADOW_PASS) {
#ifdef CASA
		cortada = corte > 0.5 && no_mundo.y > piso - 0.002; // de cima, as paredes do térreo ficam inteiras
#endif
		if (cortada && no_mundo.y > piso + 0.4005) discard;
		bool atras = false;
#ifdef CASA
		atras = na_casa > 0.5 && no_mundo.y > piso - 0.002; // na casa em que ele está, a parede que não baixou fica atrás dele
#endif
#ifdef FOLHA
		atras = false;
#endif
		if (!cortada && !atras && (alvo.y < 1.0 || no_mundo.y > alvo.y - 0.85)) { // o que está abaixo dos pés não tapa ninguém
			vec3 d = no_mundo - alvo;
			float raio = length(d - para_camera * dot(d, para_camera));
#ifdef FOLHA
			if (na_casa > 0.5) raio = raio * 1.4 + 0.4; // só perto dele, para as outras portas ficarem inteiras
#endif
			if (dot(d.xz, vec2(0.70710678)) > 0.25 && raio < 2.3) {
#ifndef VENTO
				if (!FRONT_FACING) discard;
#endif
				if (trama(FRAGCOORD.xy) > mix(0.14, 1.0, smoothstep(1.5, 2.3, raio))) discard;
			}
		}
#ifdef COPA
		if (dentro > 0.1) { // o olhar que passa por aqui entra na construção logo atrás?
			vec3 a = (no_mundo - vec3(interior.x, piso, interior.y)) / para_camera, b = (no_mundo - vec3(interior.z, piso + 2.7, interior.w)) / para_camera;
			float entra = max(max(b.x, b.y), b.z), sai = min(min(a.x, a.y), a.z);
			if (sai > 0.0 && (entra <= 0.0 || trama(FRAGCOORD.xy) < smoothstep(-0.9, 0.3, sai - entra))) discard; // ou um galho já está dentro dela
		}
#endif
	}
#endif
#ifdef FINA // a luz não muda quando se vê o verso
	if (!FRONT_FACING) NORMAL = -NORMAL;
#endif
#ifdef RELEVO
	NORMAL = com_relevo(NORMAL, VERTEX, UV, texture(relevo, uv).xyz);
#endif
	ALBEDO = cor;
	ROUGHNESS = 1.0;
	EMISSION = luz_do_ceu(cor, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
#ifdef ALTA
	if (cortada && !FRONT_FACING) { // miolo da parede
		ALBEDO = vec3(0.0);
		EMISSION = vec3(0.10, 0.085, 0.07) * ceu_agora;
	}
#endif
#ifdef OPACIDADE
	ALPHA = OPACIDADE;
#endif
}

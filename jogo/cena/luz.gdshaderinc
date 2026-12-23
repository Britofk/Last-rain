// Luz e cor comuns a todos os materiais do jogo.

/// Cor e força da luz do céu neste momento: 1 ao meio-dia (ver tempo.gd).
global uniform vec3 ceu_agora;

/// Claridade do céu e reflexo do chão, somados à luz do sol. "n" no mundo.
vec3 luz_do_ceu(vec3 cor, vec3 n) {
	return cor * mix(vec3(0.153, 0.144, 0.107), vec3(0.565, 0.651, 0.672), 0.5 * n.y + 0.5) * 0.796 * ceu_agora;
}

/// Tabuleiro fino e irregular: esconde pontos sem precisar de transparência.
float trama(vec2 pixel) {
	return fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
}

/// Relevo de uma textura, sem depender de tangentes no modelo.
vec3 com_relevo(vec3 n, vec3 p, vec2 uv, vec3 relevo) {
	vec3 dx = dFdx(p), dy = dFdy(p);
	vec2 ux = dFdx(uv), uy = dFdy(uv);
	float det = ux.x * uy.y - uy.x * ux.y;
	if (abs(det) < 1e-12) return n;
	vec3 t = (dx * uy.y - dy * ux.y) * sign(det), b = (dy * ux.x - dx * uy.x) * sign(det);
	float e = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-20));
	vec3 r = relevo * 2.0 - 1.0;
	return normalize(t * e * r.x + b * e * r.y + n * r.z);
}

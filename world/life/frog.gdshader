shader_type spatial;
// A frog on a bank. Its throat never stops moving; now and then it hops away, turns round and comes back.
#include "res://world/life/life.gdshaderinc"

void vertex() {
	float own = INSTANCE_CUSTOM.x;
	float every = 11.0+9.0*INSTANCE_CUSTOM.y;     // seconds from one pair of hops to the next
	float t = fract(TIME/every+own)*every;
	float halfway = every*0.55;
	float throat = 1.0-smoothstep(0.006, 0.022, distance(VERTEX, vec3(0.0, 0.022, -0.032)));
	VERTEX += NORMAL*throat*0.0028*max(sin(TIME*7.0+own*40.0), 0.0);
	// In the air: hind legs out, then gathered in again.
	float air = sin(PI*clamp(t/0.42, 0.0, 1.0))+sin(PI*clamp((t-halfway)/0.42, 0.0, 1.0));
	VERTEX.z += air*0.055*smoothstep(0.0, 0.05, VERTEX.z)*(1.0-smoothstep(0.02, 0.035, VERTEX.y));
	float away = smoothstep(0.0, 0.42, t)-smoothstep(halfway, halfway+0.42, t);
	float about = PI*(smoothstep(halfway-1.3, halfway-1.0, t)-smoothstep(every-1.3, every-1.0, t));
	VERTEX = turned(VERTEX, about)+vec3(0.0, air*0.13, -away*0.32);
	NORMAL = turned(NORMAL, about);
	TANGENT = turned(TANGENT, about);
}

void fragment() {
	vec3 o = texture(orm, UV).rgb;
	eye = o.b;
	ALBEDO = texture(paint, UV).rgb*COLOR.rgb*0.7;
	NORMAL_MAP = texture(relief, UV).xyz;
	ROUGHNESS = o.g;
}

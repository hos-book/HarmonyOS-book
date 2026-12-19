use std::f64::consts::PI;

#[repr(C)]
pub struct PlayerMotion {
    fraction: f64,
    velocity_y: f64,
    finished: bool,
}

// 取欠阻尼阶跃响应的首个峰值作为终点，起落速度均为零。
// 时间映射放缓起步，位置与速度使用同一解析式，跨帧接管时沿用 vp/s。
#[no_mangle]
pub extern "C" fn hsda_player_motion(
    start_y: f64,
    velocity_y: f64,
    travel: f64,
    expand: bool,
    elapsed_ms: f64,
) -> PlayerMotion {
    let duration = if expand { 0.50 } else { 0.45 };
    let seconds = elapsed_ms / 1000.0;
    let target = if expand { 0.0 } else { travel };
    if seconds >= duration || (start_y == target && velocity_y == 0.0) {
        return PlayerMotion {
            fraction: if expand { 1.0 } else { 0.0 },
            velocity_y: 0.0,
            finished: true,
        };
    }

    let t = seconds / duration;
    let phase = t * (0.48 + 0.52 * t);
    let rate = (0.48 + 1.04 * t) / duration;
    let damping = 3.1_f64;
    let (sin, cos) = (PI * phase).sin_cos();
    let peak = 1.0 + (-damping).exp();
    let decay = (-damping * phase).exp();
    let weight = (1.0 - decay * (cos + damping / PI * sin)) / peak;
    let speed = rate * decay * (PI + damping * damping / PI) * sin / peak;

    // 惯性沿原方向消散，反向点击先制动再折返，位移受剩余行程约束。
    let room = if velocity_y > 0.0 { travel - start_y } else { start_y };
    let carry = if room > 0.0 { room / (room + velocity_y.abs() * seconds) } else { 0.0 };
    let drift_y = start_y + velocity_y * seconds * carry;
    let y = drift_y + (target - drift_y) * weight;
    PlayerMotion {
        fraction: 1.0 - y / travel,
        velocity_y: velocity_y * carry * carry * (1.0 - weight) + (target - drift_y) * speed,
        finished: false,
    }
}

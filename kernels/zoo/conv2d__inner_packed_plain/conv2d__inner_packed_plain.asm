{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.mult_ds ~ '.L' %}
{% set width = cr.width ~ '.L' %}
{% set tail = taps % 128 %}
{% set fast_quad = out_pack == 4 and pack * in0_d3 == 128 and in0_d3 == out0_d3 and in0_d3 >= 16 and padding == 1 %}
{% set wide_quad = direct == 1 %}

{% macro direct_panel(ky, count, tag) %}
 SET LR7 CR0 ; SET LR12 CR0 ;;
 DEC LR7 1 ; INC LR12 {{3 * count - 2}} ; LD.MULT R0 LR6 {{cr.weights}} ;;
 LD.MULT.CYCLIC LR4 {{cr.patches}} LR13 ; INC LR6 1 ;;
 direct_mac_{{ky}}_{{tag}}:
 {% if ky != 1 %}LD.MULT.CYCLIC LR5 {{cr.patches}} LR14 ; DEC LR8 1 ;;{% endif %}
 MULT.RC.VE LR8 LR7 0 LR9 {{cr.mult_ds}}.H {{qi}} ; ACC.ADD ; INC LR7 1 ; DEC LR8 {{2 if ky == 1 else 1}} {% if ky != 1 %}; ADD LR5 LR5 {{cr.step}}{% endif %} ;;
 MULT.RC.VE LR8 LR7 0 LR0 {{cr.mult_ds}}.H {{qi}} ; ACC.ADD ; INC LR7 1 ; INC LR8 1 ;;
 MULT.RC.VE LR8 LR7 0 LR10 {{cr.mult_ds}}.H {{qi}} ; ACC.ADD ; INC LR7 1 ; INC LR8 1 ; ADD LR4 LR4 {{cr.step}} ; LD.MULT.CYCLIC LR4 {{cr.patches}} LR13 ; BLT.S LR7 LR12 direct_mac_{{ky}}_{{tag}} ;;
{% endmacro %}

{# Two packed image rows are one output vector. Odd vertical offsets
   straddle cyclic slots; horizontal padding is masked in the multiply. #}
{% macro pair_taps(slot, next_a, next_b, aligned, top, bottom, target, advance=false) %}
 MULT.RC.VE LR12 LR6 0 LR13 {{cr.mult_ds}}.H {{qi}} ; ACC.ADD ; INC LR6 1 ; ADD LR12 {{slot}} {{'LR14' if aligned else 'LR15'}} {% if advance %}; ADD LR4 LR4 {{cr.step}}{% elif next_a %}; {% if top %}LD.MULT.CYCLIC LR0 {{cr.masks}} {{next_a}}{% else %}LD.MULT.CYCLIC LR4 {{cr.in0}} {{next_a}} ; ADD LR4 LR4 {{cr.step}}{% endif %}{% endif %} ;;
 MULT.RC.VE LR12 LR6 0 LR0 {{cr.mult_ds}}.H {{qi}} ; ACC.ADD ; INC LR6 1 ; INC LR12 1 {% if advance %}; ADD LR5 LR5 {{cr.step}}{% elif next_b and not aligned %}; {% if bottom %}LD.MULT.CYCLIC LR0 {{cr.masks}} {{next_b}}{% else %}LD.MULT.CYCLIC LR5 {{cr.in0}} {{next_b}} ; ADD LR5 LR5 {{cr.step}}{% endif %}{% endif %} ;;
 MULT.RC.VE LR12 LR6 0 LR14 {{cr.mult_ds}}.H {{qi}} ; ACC.ADD ; INC LR6 1 ; INC LR12 1 {% if target %}; BLT.S LR6 LR7 {{target}}{% endif %} ;;
{% endmacro %}

{% macro pair_panel(count, tag, aligned, top, bottom, advance) %}
 LD.MULT R0 LR3 {{cr.weights}} ; INC LR3 1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 {% if top %}LD.MULT.CYCLIC LR0 {{cr.masks}} LR8{% else %}LD.MULT.CYCLIC LR4 {{cr.in0}} LR8{% endif %} ; DEC LR6 1 {% if count > 2 %}; INC LR7 {{3 * count - 8}}{% endif %} ;;
 {% if not aligned %}{% if bottom %}LD.MULT.CYCLIC LR0 {{cr.masks}} LR9{% else %}LD.MULT.CYCLIC LR5 {{cr.in0}} LR9{% endif %} ;;{% endif %}
 {% if count > 2 %}
 pair_mac_{{tag}}:
 {{pair_taps('LR8', 'LR10', 'LR11', aligned, top, bottom, '')}}
 {{pair_taps('LR10', 'LR8', 'LR9', aligned, top, bottom, 'pair_mac_' ~ tag)}}
 {% endif %}
 {{pair_taps('LR8', 'LR10', 'LR11', aligned, top, bottom, '')}}
 {{pair_taps('LR10', '', '', aligned, top, bottom, '', advance)}}
{% endmacro %}

{% macro pair_ky(ky, tag, top=false, bottom=false) %}
 {{'ADD LR4 LR1 LR14' if ky == 0 else 'SET LR4 LR1'}} ; {{'ADD LR5 LR1 LR13' if ky == 2 else 'SET LR5 LR1'}} ;;
 {% for panel in range(direct_panels) %}
 {{pair_panel([42, in0_d1 - 42 * panel] | min, tag ~ '_' ~ panel, ky == 1, top, bottom, not loop.last)}}
 {% endfor %}
{% endmacro %}

{% if pair_direct %}
 {# Ping-pong slot pairs: prefetch the next channel while consuming this one. #}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
 SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 INC LR9 128 ; INC LR10 128 ; INC LR11 128 ;;
 INC LR10 128 ; INC LR11 128 ; SET LR13 CR0 ;;
 INC LR11 128 ; INC LR13 1 ; SET LR14 CR0 ;;
 DEC LR14 1 ; SET LR15 CR0 ;;
 INC LR15 63 ;;
 packed_tile:
 SET LR2 LR1 ; SET LR3 CR0 ;;
 DEC LR3 1 ;;
 packed_output:
 LD.MULT.CYCLIC LR3 {{cr.weights}} LR8 ; INC LR3 1 ;;
 MULT.RC.VE LR8 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; BEQ LR1 CR0 packed_top ;;
 {{pair_ky(0, 'upper')}}
 B packed_middle ;;
 packed_top:
 {{pair_ky(0, 'top', top=true)}}
 packed_middle:
 {{pair_ky(1, 'middle')}}
 BGE.S LR1 {{cr.input_y_bound}} packed_bottom ;;
 {{pair_ky(2, 'lower')}}
 B packed_store ;;
 packed_bottom:
 {{pair_ky(2, 'bottom', bottom=true)}}
 packed_store:
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{width}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 ADD LR2 LR2 {{cr.yend}}.H ; BLT.S LR3 {{cr.weight_end}} packed_output ;;
 INC LR1 1 ;;
 BLT.S LR1 {{cr.yend}}.H packed_tile ;;
 HALT ;;
{% elif wide_quad %}
 {# Copy packed rows individually to preserve their scales, inserting zero
    guard rows so both cyclic slots can be loaded without edge branches. #}
 SET LR0 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
 INC LR13 128 ; INC LR14 128 ;;
 INC LR14 128 ;;
 SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 LD.MULT.CYCLIC LR0 {{cr.masks}} LR0 ;;
 direct_copy_channel:
 MULT.RC.VE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.patches}} LR5 ;;
 SET LR7 CR0 ;;
 direct_copy_row:
 LD.MULT.CYCLIC LR4 {{cr.in0}} LR13 ;;
 MULT.RC.VE LR13 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.patches}} LR5 ; INC LR5 1 ; INC LR4 1 ; INC LR7 1 ;;
 SET LR12 LR7 ;;
 INC LR12 2 ;;
 BLT.S LR12 {{cr.step}} direct_copy_row ;;
 MULT.RC.VE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.patches}} LR5 ; INC LR5 1 ;;
 INC LR5 1 ; INC LR6 1 ;;
 BLT.S LR6 {{cr.in0_d1}} direct_copy_channel ;;
 SET LR1 LR5 ; SET LR7 CR0 ;;
 direct_copy_guard:
 ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.patches}} LR5 ;;
 INC LR5 1 ; INC LR7 1 ;;
 BLT.S LR7 {{cr.step}} direct_copy_guard ;;
 SET LR3 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
 SET LR10 CR0 ; INC LR9 1 ;;
 DEC LR10 1 ;;
 direct_tile:
 SET LR6 CR0 ; SET LR11 LR2 ;;
 direct_output:
 LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR6 1 ;;
 {% for ky in range(3) %}
 SET LR4 LR3 ; SET LR8 LR13 ; SET LR15 CR0 ;;
 {% if ky %}INC LR4 1 ;;{% endif %}
 SET LR5 LR4 ; INC LR8 {{[113, 1, 17][ky]}} ;;
 INC LR5 1 ;;
 {% if 0 < in0_d1 // 42 <= 8 %}
 {% for panel in range(in0_d1 // 42) %}{{direct_panel(ky, 42, 'full_' ~ panel)}}{% endfor %}
 {% elif in0_d1 // 42 %}
 direct_panel_loop_{{ky}}:
 {{direct_panel(ky, 42, 'full')}}
 INC LR15 1 ;;
 SET LR12 CR0 ;;
 INC LR12 {{in0_d1 // 42}} ;;
 BLT.S LR15 LR12 direct_panel_loop_{{ky}} ;;
 {% endif %}
 {% if in0_d1 % 42 %}{{direct_panel(ky, in0_d1 % 42, 'tail')}}{% endif %}
 {% endfor %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{width}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
 ACTIVATE.QUANTIZE identity {{full}} {{cr.qf_out0}}.L {{cr.patches}} LR1 ; SET LR12 LR13 ;;
 LD.MULT.CYCLIC LR1 {{cr.patches}} LR13 ; INC LR12 64 ;;
 MULT.RC.VE LR12 CR1 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{width}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
 DEC LR2 1 ;;
 ADD LR2 LR2 {{cr.yend}}.H ; BLT.S LR6 {{cr.weight_end}} direct_output ;;
 SET LR2 LR11 ;;
 INC LR2 2 ; INC LR3 1 ;;
 SET LR12 CR0 ;;
 INC LR12 {{out0_d2 // 8}} ;;
 BLT.S LR3 LR12 direct_tile ;;
 HALT ;;
{% else %}

{% macro cursor(row, lane, delta, tag) %}
 SET {{row}} CR0 ; SET LR4 LR5 ; SET {{lane}} LR13 ;;
 {% if delta %}INC LR4 {{delta}} ;;{% endif %}
 BLT.S LR4 CR0 invalid_{{tag}} ;;
 BGE.S LR4 {{cr.input_y_bound}} invalid_{{tag}} ;;
 div_{{tag}}:
 DEC LR4 {{pack}} ;;
 BLT.S LR4 CR0 rem_{{tag}} ;;
 INC {{row}} 1 ; B div_{{tag}} ;;
 rem_{{tag}}:
 INC LR4 {{pack}} ;;
 BEQ LR4 CR0 ready_{{tag}} ;;
 lane_{{tag}}:
 INC {{lane}} {{in0_d3}} ; DEC LR4 1 ;;
 BNE LR4 CR0 lane_{{tag}} ;;
 B ready_{{tag}} ;;
 invalid_{{tag}}:
 DEC {{row}} 1 ;;
 ready_{{tag}}:
{% endmacro %}

{% macro quad_patch(kx) %}
 MULT.RC.VE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
 {% for half in range(4) %}
 {{cursor('LR14', 'LR8', half, 'quad_' ~ kx ~ '_' ~ half)}}
 SET LR4 CR0 ;;
 INC LR4 {{kx + 1 + 3 * half}} ;;
 LD.MULT R0 LR4 {{cr.masks}} ;;
 BLT.S LR14 CR0 quad_skip_{{kx}}_{{half}} ;;
 ADD LR14 LR14 LR7 ;;
  LD.MULT.CYCLIC LR14 {{cr.in0}} LR13 ;;
  {% set dx = kx - padding - half * out0_d3 %}
  {% if dx %}{{'INC' if dx > 0 else 'DEC'}} LR8 {{dx | abs}} ;;{% endif %}
  {% if in0_d3 == 8 and out0_d3 == 8 %}
  SET LR4 LR3 ;;
  INC LR4 1 ;;
  BEQ LR5 LR4 quad_normal_{{kx}}_{{half}} ;;
  ADD LR4 LR6 LR14 ; DEC LR8 8 ;;
  LD.MULT.CYCLIC LR4 {{cr.patches}} LR13 ;;
  LD.MULT.CYCLIC LR4 {{cr.patches}} LR0 ;;
  quad_normal_{{kx}}_{{half}}:
  {% endif %}
  MULT.RC.VV LR8 R0 0 LR0 {{full}} {{qi}} ; ACC.ADD ;;
 quad_skip_{{kx}}_{{half}}:
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{width}} {{qi}} {{cr.patches}} LR1 ;;
 INC LR1 1 ;;
{% endmacro %}

{% macro pair_half(kx, half) %}
 {% set row = 'LR7' if half == 0 else 'LR14' %}
 {% set lane = 'LR8' if half == 0 else 'LR12' %}
 {% if in0_d3 == 64 and out0_d3 == 64 and padding == 1 %}
 {% if half != 0 %}SET LR4 CR0 ; SET LR11 {{lane}} ;;{% endif %}
 BLT.S {{row}} CR0 skip_{{kx}}_{{half}} ; INC LR4 {{kx + 1 + 3 * half}} ;;
 {% set dx = kx - padding - half * out0_d3 %}
 LD.MULT R0 LR4 {{cr.masks}} {% if dx %}; {{'INC' if dx > 0 else 'DEC'}} LR11 {{dx | abs}}{% endif %} ;;
 LD.MULT.CYCLIC {{row}} {{cr.in0}} LR13 ;;
 MULT.RC.VV LR11 R0 0 LR0 {{full}} {{qi}} ; ACC.ADD ;;
 skip_{{kx}}_{{half}}:
 {% else %}
 SET LR4 CR0 ; SET LR11 {{lane}} ;;
 INC LR4 {{kx + 1 + 3 * half}} ;;
 LD.MULT R0 LR4 {{cr.masks}} ;;
 BLT.S {{row}} CR0 skip_{{kx}}_{{half}} ;;
 LD.MULT.CYCLIC {{row}} {{cr.in0}} LR13 ;;
 {% set dx = kx - padding - half * out0_d3 %}
 {% if dx %}{{'INC' if dx > 0 else 'DEC'}} LR11 {{dx | abs}} ;;{% endif %}
 MULT.RC.VV LR11 R0 0 LR0 {{full}} {{qi}} ; ACC.ADD ;;
 skip_{{kx}}_{{half}}:
 {% endif %}
{% endmacro %}

{% macro pair_patch(kx) %}
 {% if in0_d3 == 64 and out0_d3 == 64 and padding == 1 %}
 MULT.RC.VE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; SET LR4 CR0 ; SET LR11 LR8 ;;
 {% else %}
 MULT.RC.VE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
 {% endif %}
 {{pair_half(kx, 0)}}
 {{pair_half(kx, 1)}}
 ACTIVATE.QUANTIZE identity {{width}} {{qi}} {{cr.patches}} LR1 ;;
 INC LR1 1 ;;
{% endmacro %}

{% macro patch(kx) %}
 SET LR11 LR8 ; SET LR12 CR0 ;;
 INC LR12 {{kx + 1}} ;;
 {% set dx = kx - padding %}
 {% if dx %}{{'INC' if dx > 0 else 'DEC'}} LR11 {{dx | abs}} ;;{% endif %}
 LD.MULT R0 LR12 {{cr.masks}} ;;
 {% if stride == 2 %}
 MULT.RC.VV LR11 R0 0 LR0 {{full}} {{qi}} ; ACC.STRIDE 64 on off LR0 ;;
 {% else %}
 MULT.RC.VV LR11 R0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
 {% endif %}
 ACTIVATE.QUANTIZE identity {{width}} {{qi}} {{cr.patches}} LR1 ;;
 INC LR1 1 ;;
{% endmacro %}

{% macro reduce_panel(count, tag, limit) %}
 LD.MULT R0 LR6 {{cr.weights}} ; SET LR7 CR0 ;;
 LD.MULT.CYCLIC LR4 {{cr.patches}} LR13 ; INC LR6 1 ; DEC LR7 1 ;;
 {% if count > 1 %}
 mac_{{tag}}:
 MULT.RC.VE LR13 LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.patches}} LR13 ; INC LR7 1 ; INC LR4 1 ; BLT.S LR7 {{limit}} mac_{{tag}} ;;
 {% endif %}
 MULT.RC.VE LR13 LR7 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ;;
{% endmacro %}

SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
SET LR13 CR0 ; SET LR9 CR0 ;;
 INC LR13 128 ;;
 {% if in0_d3 == 8 and out0_d3 == 8 and out_pack == 4 %}
 {# Rotate every physical input row by eight lanes once, so all later
    windows start on a board-supported boundary. #}
 SET LR6 {{cr.in0_d1}} ;;
 {% for z in range(8) %}ADD LR6 LR6 {{cr.in0_d1}} ;;{% endfor %}
 SET LR7 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
 SET LR12 LR13 ;;
 INC LR12 128 ;;
 rotate_row:
 ADD LR1 LR6 LR7 ; LD.MULT.CYCLIC LR7 {{cr.in0}} LR13 ;;
 LD.MULT.CYCLIC LR7 {{cr.in0}} LR12 ;;
 {% for shift in [3,3,2] %}
 SET LR8 LR13 ;;
 INC LR8 {{shift}} ;;
 MULT.RC.VE LR8 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{full}} {{qi}} {{cr.patches}} LR1 ;;
 {% if not loop.last %}LD.MULT.CYCLIC LR1 {{cr.patches}} LR13 ;;
 LD.MULT.CYCLIC LR1 {{cr.patches}} LR12 ;;{% endif %}
 {% endfor %}
 INC LR7 1 ; INC LR10 1 ;;
 BLT.S LR10 {{cr.step}} rotate_row ;;
 SET LR10 CR0 ; INC LR14 1 ;;
 BLT.S LR14 {{cr.in0_d1}} rotate_row ;;
 {% endif %}
{% if padding %}DEC LR3 {{padding}} ;;{% endif %}
{% if tail > 3 %}INC LR9 {{tail - 3}} ;;{% elif tail == 2 %}DEC LR9 1 ;;{% endif %}
spatial_row:
 {% if in0_d3 == 8 and out0_d3 == 8 and out_pack == 4 %}
 SET LR6 {{cr.in0_d1}} ;;
 {% for z in range(8) %}ADD LR6 LR6 {{cr.in0_d1}} ;;{% endfor %}
 {% endif %}
LD.MULT.CYCLIC LR0 {{cr.masks}} LR0 ; SET LR1 CR0 ; SET LR5 LR3 ;;
ky:
 {% if fast_quad %}
 {# A four-row window is contiguous across two consecutive cyclic slots.
    Load zero into the slots first for the top/bottom padding cases. #}
 SET LR12 LR13 ; SET LR7 CR0 ; SET LR8 LR13 ;;
 INC LR12 128 ; SET LR4 LR5 ; SET LR10 CR0 ;;
 LD.MULT.CYCLIC LR0 {{cr.masks}} LR13 ;;
 LD.MULT.CYCLIC LR0 {{cr.masks}} LR12 ;;
 BLT.S LR5 CR0 quad_top ;;
 quad_div:
 DEC LR4 {{pack}} ;;
 BLT.S LR4 CR0 quad_rem ;;
 INC LR7 1 ; B quad_div ;;
 quad_top:
 DEC LR7 1 ;;
 quad_rem:
 INC LR4 {{pack}} ;;
 BEQ LR4 CR0 quad_cursor_ready ;;
 quad_lane:
 INC LR8 {{in0_d3}} ; DEC LR4 1 ;;
 BNE LR4 CR0 quad_lane ;;
 quad_cursor_ready:
 SET LR14 LR7 ; SET LR11 CR0 ;;
 INC LR14 1 ; DEC LR1 1 ;;
 BGE.S LR14 {{cr.step}} quad_sliding_channel ;;
 INC LR11 1 ;;
 quad_sliding_channel:
 BLT.S LR5 CR0 quad_first_loaded ;;
 LD.MULT.CYCLIC LR7 {{cr.in0}} LR13 ;;
 quad_first_loaded:
 BEQ LR11 CR0 quad_second_loaded ;;
 LD.MULT.CYCLIC LR14 {{cr.in0}} LR12 ;;
 quad_second_loaded:
 SET LR4 LR8 ; SET LR6 CR0 ;;
 DEC LR4 1 ; INC LR6 13 ;;
 {% for kx in range(3) %}
 LD.MULT R0 LR6 {{cr.masks}} ;;
 MULT.RC.VV LR4 R0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{width}} {{qi}} {{cr.patches}} LR1 ; INC LR1 1 ;;
 INC LR4 1 ; INC LR6 1 ;;
 {% endfor %}
 ADD LR7 LR7 {{cr.step}} ; ADD LR14 LR14 {{cr.step}} ; INC LR10 1 ;;
 BLT.S LR10 {{cr.in0_d1}} quad_sliding_channel ;;
 INC LR1 1 ;;
 {% elif out_pack == 4 %}
 SET LR7 CR0 ; SET LR10 CR0 ;;
 {% if in0_d3 == 8 and out0_d3 == 8 %}
 {{cursor('LR7', 'LR8', 0, 'quad_fast_first')}}
 {{cursor('LR14', 'LR12', 3, 'quad_fast_last')}}
 BLT.S LR7 CR0 quad_slow_setup ;;
 BNE LR7 LR14 quad_slow_setup ;;
 SET LR4 LR3 ;;
 INC LR4 1 ;;
 BEQ LR5 LR4 quad_fast_normal ;;
 ADD LR7 LR7 LR6 ; DEC LR8 8 ;;
 B quad_fast_rotated ;;
 quad_fast_normal:
 SET LR10 CR0 ;;
 quad_fast_normal_loop:
 LD.MULT.CYCLIC LR7 {{cr.in0}} LR13 ;;
 B quad_fast_compute ;;
 quad_fast_rotated:
 SET LR10 CR0 ;;
 quad_fast_rotated_loop:
 LD.MULT.CYCLIC LR7 {{cr.patches}} LR13 ;;
 quad_fast_compute:
 SET LR4 CR0 ; SET LR11 LR8 ;;
 INC LR4 13 {% if padding %}; DEC LR11 1{% endif %} ;;
 {% for kx in range(3) %}
 LD.MULT R0 LR4 {{cr.masks}} ;;
 MULT.RC.VV LR11 R0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{width}} {{qi}} {{cr.patches}} LR1 ;;
 INC LR1 1 ; INC LR4 1 ; INC LR11 1 ;;
 {% endfor %}
 ADD LR7 LR7 {{cr.step}} ; INC LR10 1 ;;
 BGE.S LR10 {{cr.in0_d1}} next_ky ;;
 SET LR4 LR3 ;;
 INC LR4 1 ;;
 BEQ LR5 LR4 quad_fast_normal_loop ;;
 B quad_fast_rotated_loop ;;
 quad_slow_setup:
 SET LR7 CR0 ; SET LR10 CR0 ;;
 {% endif %}
 quad_channel:
{% for kx in range(3) %}{{quad_patch(kx)}}{% endfor %}
INC LR10 1 ; ADD LR7 LR7 {{cr.step}} ;;
BLT.S LR10 {{cr.in0_d1}} quad_channel ;;
{% elif out_pack == 2 %}
 {{cursor('LR7', 'LR8', 0, 'first')}}
 {{cursor('LR14', 'LR12', 1, 'second')}}
 SET LR10 CR0 ;;
 {% if in0_d3 == 64 and out0_d3 == 64 and stride == 1 and padding == 1 and in0_d2 % 2 == 0 %}
 BNE LR8 LR13 paired_channel ;;
 BNE LR7 LR14 paired_channel ;;
 DEC LR1 1 ; SET LR14 {{cr.in0_d1}} ;;
 DEC LR14 1 ;;
 aligned_channel:
 LD.MULT.CYCLIC LR7 {{cr.in0}} LR13 ; SET LR4 CR0 ; SET LR11 LR13 ;;
 {% for kx in range(3) %}
 {% if kx == 0 %}DEC LR11 1 ; INC LR4 7 ;;{% else %}INC LR11 1 ; INC LR4 1 ;;{% endif %}
 LD.MULT R0 LR4 {{cr.masks}} ;;
 MULT.RC.VV LR11 R0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{width}} {{qi}} {{cr.patches}} LR1 ; INC LR1 1 ;;
 {% endfor %}
 ADD LR7 LR7 {{cr.step}} ; INC LR10 1 ; BLT.S LR10 LR14 aligned_channel ;;
 INC LR1 1 ;;
 B next_ky ;;
 {% endif %}
 paired_channel:
 {% for kx in range(3) %}{{pair_patch(kx)}}{% endfor %}
BLT.S LR7 CR0 keep_first ;;
 ADD LR7 LR7 {{cr.step}} ;;
keep_first:
BLT.S LR14 CR0 keep_second ;;
 ADD LR14 LR14 {{cr.step}} ;;
keep_second:
 INC LR10 1 ;;
 BLT.S LR10 {{cr.in0_d1}} paired_channel ;;
{% else %}
BLT.S LR5 CR0 zero_ky ;;
BGE.S LR5 {{cr.input_y_bound}} zero_ky ;;
SET LR7 CR0 ; SET LR14 LR5 ; SET LR8 LR13 ;;
{# Divide y by the input pack to find its XMEM row and cyclic lane base. #}
packed_y:
DEC LR14 {{pack}} ;;
BLT.S LR14 CR0 packed_remainder ;;
INC LR7 1 ; B packed_y ;;
packed_remainder:
INC LR14 {{pack}} ;;
BEQ LR14 CR0 source_ready ;;
lane_base:
INC LR8 {{in0_d3}} ; DEC LR14 1 ;;
BNE LR14 CR0 lane_base ;;
source_ready:
SET LR10 CR0 ;;
channel:
LD.MULT.CYCLIC LR7 {{cr.in0}} LR13 ;;
{% for kx in range(3) %}{{patch(kx)}}{% endfor %}
INC LR10 1 ; ADD LR7 LR7 {{cr.step}} ;;
BLT.S LR10 {{cr.in0_d1}} channel ;;
B next_ky ;;
zero_ky:
SET LR10 CR0 ; SET LR12 {{cr.in0_d1}} ;;
ADD LR12 LR12 {{cr.in0_d1}} ;;
ADD LR12 LR12 {{cr.in0_d1}} ;;
MULT.RC.VE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
zero_patch:
ACTIVATE.QUANTIZE identity {{width}} {{qi}} {{cr.patches}} LR1 ;;
INC LR1 1 ; INC LR10 1 ;;
BLT.S LR10 LR12 zero_patch ;;
{% endif %}
next_ky:
INC LR5 1 ; SET LR14 LR3 ;;
INC LR14 3 ;;
BLT.S LR5 LR14 ky ;;

SET LR6 CR0 ; SET LR8 CR0 ; SET LR11 LR2 ;;
INC LR8 125 ;;
output_channel:
LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ; SET LR12 CR0 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR6 1 ;;
SET LR4 CR0 ; SET LR10 CR0 ;;
{% if taps // 128 %}
panel:
{{reduce_panel(128, 'full', 'LR8')}}
INC LR10 1 ;;
{% if tail %}
SET LR14 LR15 ;;
DEC LR14 1 ;;
BLT.S LR10 LR14 panel ;;
{% else %}
BLT.S LR10 LR15 panel ;;
{% endif %}
{% endif %}
{% if tail %}{{reduce_panel(tail, 'tail', 'LR9')}}{% endif %}
{% macro write_out(ds) %}
ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endmacro %}
{% if out0_d2 % out_pack %}
SET LR14 LR3 ;;
INC LR14 {{out_pack - 1}} ;;
BLT.S LR14 {{cr.yend}}.L store_pair ;;
{{write_out(cr.width ~ '.H')}}
B stored ;;
store_pair:
{% endif %}
 {{write_out(width)}}
stored:
ADD LR2 LR2 {{cr.yend}}.H ;;
BLT.S LR6 {{cr.weight_end}} output_channel ;;
 SET LR2 LR11 ; INC LR3 {{stride * out_pack}} ;;
 INC LR2 1 ;;
BLT.S LR3 {{cr.yend}}.L spatial_row ;;
HALT ;;
{% endif %}

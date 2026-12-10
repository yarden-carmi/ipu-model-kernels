{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set compact_wide = chunks == 2 and cin == 64 and groups == 1 and kh == 3 and kw == 3 %}
{% set single_tile = chunks == 2 and cin == 1 and kh == 3 and kw == 3 and padding == 0 and stride == 1 %}
{% set serpentine = single_tile and ob == 1 and out0_d3 % 2 == 0 %}
{% if serpentine %}
{% macro pixel(reverse) %}
    SET LR6 LR3 ; SET LR7 LR3 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ; INC LR6 1 ; INC LR7 2 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ; SET LR4 LR12 ;;
    {% for y in range(3) %}
    {% if y > 0 %}
    ADD LR9 LR4 CR1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT R1 LR9 {{ cr.in0 }} ;;
    {% endif %}
    {% for sel in ['LR3','LR6','LR7'] %}
    MULT.RC.VE LR0 {{ sel }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD {% if y == 2 and loop.last %}; SET LR5 CR0{% else %}; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1{% endif %}{% if reverse and y == 0 and loop.first %} ; INC LR4 4{% endif %}{% if y < 2 and loop.last %} ; {{ 'DEC' if reverse else 'INC' }} LR4 2{% endif %} ;;
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 {% if not reverse %}; INC LR5 11{% else %}; BLT.S LR3 {{ cr.xend }} out_x_fast{% endif %} ;;
{% endmacro %}
    SET LR12 CR0 ; SET LR1 CR0 ; SET LR0 CR0 ;;
    DEC LR1 1 ;;
out_y_fast:
    SET LR3 CR0 ; SET LR9 LR12 ; SET LR5 CR0 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;
    INC LR9 1 ; LD.MULT R1 LR9 {{ cr.in0 }} ;;
out_x_fast:
    {{ pixel(false) }}
    {{ pixel(true) }}
    BLT.S LR12 LR10 next_y_fast ;;
    HALT ;;
next_y_fast:
    INC LR12 2 ; B out_y_fast ;;
    HALT ;;
{% else %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro wide_row(b, y, interior=false) %}
{% if padding != 0 %}
    BLT.S LR4 CR0 wide_skip_{{b}}_{{y}} ;;
    BGE.S LR4 {{ cr.v9 }} wide_skip_{{b}}_{{y}} ;;
{% endif %}
    {% if not single_tile %}SET LR9 LR4 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;{% elif y == 0 %}LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;{% endif %}
{% set small_ic = in0_d1 <= 3 %}
{% if not small_ic %}
    SET LR8 CR0 ;;
wide_ic_{{b}}_{{y}}:
{% endif %}
{% for ic in range(in0_d1 if small_ic else 1) %}
    {% if interior or padding == 0 %}
    {% if not (single_tile and y == 0) %}
    {% if single_tile %}SET LR9 LR4 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;{% else %}LD.MULT R0 LR9 {{ cr.in0 }} ;;{% endif %}
    INC LR9 1 ; LD.MULT R1 LR9 {{ cr.in0 }} ;;
    {% endif %}
    {% else %}
    {% if padding %}
    BGE.S LR3 {{ cr.v11 }}.H wide_zero_first_{{b}}_{{y}}_{{ic}} ;;
    {% endif %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; B wide_first_ready_{{b}}_{{y}}_{{ic}} ;;
wide_zero_first_{{b}}_{{y}}_{{ic}}:
    LD.MULT R0 LR2 {{ cr.weights }} ;;
wide_first_ready_{{b}}_{{y}}_{{ic}}:
    INC LR9 1 ; BGE.S LR3 {{ cr.v11 }}.L wide_load_second_{{b}}_{{y}}_{{ic}} ;;
    LD.MULT R1 LR2 {{ cr.weights }} ; B wide_second_ready_{{b}}_{{y}}_{{ic}} ;;
wide_load_second_{{b}}_{{y}}_{{ic}}:
    LD.MULT R1 LR9 {{ cr.in0 }} ;;
wide_second_ready_{{b}}_{{y}}_{{ic}}:
    {% endif %}
{% for x in range(kw) %}
    {% set sel = ['LR11', 'LR13', 'LR15', 'LR3', 'LR6', 'LR7', 'LR14'][x + 3 - padding] %}
    MULT.RC.VE LR0 {{ sel }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 {% if single_tile and loop.last %}; ADD LR4 LR4 {{ cr.offsets }}{% if y == kh - 1 and ob == 1 %} ; INC LR1 1{% endif %}{% endif %} ;;
    {% if not single_tile and (not compact_wide or x != 1) %}
    MULT.RC.VE LR0 {{ sel }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 {% if loop.last %}{% if padding == 0 and small_ic %}; ADD LR4 LR4 {{ cr.offsets }}{% else %}; INC LR9 1{% endif %}{% if not small_ic %} ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }}.L wide_ic_{{b}}_{{y}}{% endif %}{% endif %} ;;
    {% endif %}
{% endfor %}
{% endfor %}
{% if padding != 0 %}
    B wide_end_{{b}}_{{y}} ;;
wide_skip_{{b}}_{{y}}:
    ADD LR5 LR5 {{ cr.v12 }} ;;
wide_end_{{b}}_{{y}}:
{% endif %}
{% if padding != 0 or not small_ic %}
    ADD LR4 LR4 {{ cr.offsets }} ;;
{% endif %}
{% endmacro %}
{% macro tap(b) %}
    BLT.S LR6 CR0 skip_{{b}} ;;
    BGE.S LR6 {{ cr.v9 }} skip_{{b}} ;;
    BLT.S LR7 CR0 skip_{{b}} ;;
    BGE.S LR7 {{ cr.v10 }} skip_{{b}} ;;
    SET LR9 LR4 ; SET LR15 LR7 ;;
{% if chunks > 1 %}
    SET LR8 CR0 ;; INC LR8 128 ;;
    BLT.S LR15 LR8 lane_{{b}} ;;
    DEC LR15 128 ; INC LR9 1 ;;
lane_{{b}}:
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; SET LR8 CR0 ;;
ic_{{b}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; INC LR9 {{ chunks }} ;;
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}} ;;
    B tap_end_{{b}} ;;
skip_{{b}}:
    {{ offset('LR5', 2 * in0_d1) }}
tap_end_{{b}}:
{% endmacro %}
{% macro block(b) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if chunks > 1 and padding == 0 and kw == 3 %}; SET LR6 LR3 ; SET LR7 LR3{% endif %} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 {% if chunks > 1 and padding == 0 and kw == 3 %}; INC LR6 1 ; INC LR7 2{% endif %} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; SET LR4 LR12 {% if chunks == 1 %}; SET LR6 LR2 {% endif %}{% if single_tile %}; LD.MULT R1 LR2 {{ cr.in0 }}{% endif %};;
{% if chunks > 1 %}
{% if kw == 7 and kh == 7 and padding == 3 and in0_d1 == 3 %}
    BLT.S LR3 {{ cr.v11 }}.L wide_slow_{{b}} ;;
    BGE.S LR3 {{ cr.v11 }}.H wide_slow_{{b}} ;;
    SET LR8 CR0 ;; INC LR8 6 ;;
wide_fast_loop_{{b}}:
    {{ wide_row(b, 'fast', true) }}
    INC LR8 6 ; BLT.S LR8 {{ cr.v12 }} wide_fast_loop_{{b}} ;;
    B wide_rows_done_{{b}} ;;
wide_slow_{{b}}:
    SET LR8 CR0 ;; INC LR8 6 ;;
wide_slow_loop_{{b}}:
    {{ wide_row(b, 'slow') }}
    INC LR8 6 ; BLT.S LR8 {{ cr.v12 }} wide_slow_loop_{{b}} ;;
wide_rows_done_{{b}}:
{% elif kw == 3 and kh == 3 and padding == 1 %}
    BLT.S LR3 {{ cr.v11 }}.L wide_slow_{{b}} ;;
    BGE.S LR3 {{ cr.v11 }}.H wide_slow_{{b}} ;;
{% for y in range(kh) %}
    {{ wide_row(b, 'fast' ~ y, true) }}
{% endfor %}
    B wide_rows_done_{{b}} ;;
wide_slow_{{b}}:
{% for y in range(kh) %}
    {{ wide_row(b, 'slow' ~ y) }}
{% endfor %}
wide_rows_done_{{b}}:
{% else %}
{% for y in range(kh) %}
    {{ wide_row(b, y) }}
{% endfor %}
{% endif %}
{% else %}
    SET LR11 CR0 ;;
ky_{{b}}:
    SET LR7 LR3 ; SET LR13 CR0 ;;
kx_{{b}}:
    {{ tap(b) }}
    INC LR7 1 ; INC LR13 1 ; BLT.S LR13 {{ cr.v12 }} kx_{{b}} ;;
    INC LR6 1 ; INC LR11 1 ; ADD LR4 LR4 {{ cr.offsets }} ; BLT.S LR11 {{ cr.v11 }} ky_{{b}} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 {% if single_tile and ob == 1 %}; INC LR3 {{ stride }} ; SET LR5 CR0 ; LD.MULT R0 LR12 {{ cr.in0 }} ; BLT.S LR3 {{ cr.xend }} out_x{% endif %} ;;
    {% if not (single_tile and ob == 1) %}INC LR1 1 {% if single_tile and b == ob-1 %}; INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.xend }} out_x{% endif %} ;;{% endif %}
{% endmacro %}
    SET LR14 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% if single_tile and ob == 1 %}DEC LR1 1 ;;{% endif %}
    SET LR12 CR0 ;;
{% if chunks > 1 and kw == 7 and padding == 3 and in0_d3 >= 134 %}
    SET LR2 {{ cr.v10 }} ;;
{% else %}
    {{ offset('LR2', -padding) }}
{% endif %}
    {{ offset('LR12', -padding * chunks * in0_d1) }}
out_y:
    {% if single_tile %}SET LR2 LR12 ;; INC LR2 1 ;;{% endif %}
    SET LR3 CR0 ;;
    {% if single_tile and ob == 1 %}SET LR5 CR0 ; LD.MULT R0 LR12 {{ cr.in0 }} ;;{% endif %}
    {% if chunks == 1 %}{{ offset('LR3', -padding) }}{% endif %}
out_x:
{% if chunks > 1 and not (padding == 0 and kw == 3) %}
{% for reg in ['LR11', 'LR13', 'LR15', 'LR6', 'LR7', 'LR14'] %}
    {% if padding != 0 or (kw == 3 and loop.index in [4, 5]) or (kw != 3) %}
    SET {{ reg }} LR3 ;;
    {% if loop.index <= 3 %}
    DEC {{ reg }} {{ 4 - loop.index }} ;;
    BGE.S {{ reg }} CR0 selector_ready_{{ loop.index }} ;;
    SET {{ reg }} CR0 ;; INC {{ reg }} 128 ;;
    {% else %}
    INC {{ reg }} {{ loop.index - 3 }} ;;
    BLT.S {{ reg }} {{ cr.v13 }}.H selector_ready_{{ loop.index }} ;;
    SET {{ reg }} CR0 ;;
    {% endif %}
selector_ready_{{ loop.index }}:
    {% endif %}
{% endfor %}
{% endif %}
    {% if not (single_tile and ob == 1) %}SET LR5 CR0 {% if single_tile %}; LD.MULT R0 LR12 {{ cr.in0 }}{% endif %} ;;{% endif %}
{% for b in range(ob) %}
    {{ block(b) }}
{% endfor %}
    {% if not single_tile %}INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.xend }} out_x ;;{% endif %}
{% if chunks > 1 %}
    BLT.S LR12 LR10 wide_next_y ;;
    HALT ;;
wide_next_y:
    {{ offset('LR12', stride * chunks * in0_d1) }}
    B out_y ;;
{% else %}
    {{ offset('LR12', stride * chunks * in0_d1) }}
    INC LR2 {{ stride }} ; BLT.S LR2 LR10 out_y ;;
{% endif %}
    HALT ;;
{% endif %}

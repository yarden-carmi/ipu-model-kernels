{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% set reuse_row = chunks == 1 and in0_d3 > 1 and stride == 1 and padding == 1 and kh == 3 and kw == 3 %}
{% if reuse_row %}
{# Keep weight lookahead through the channel loop. In e2 the left and
   center taps use one rounded coefficient; the right uses two digits. #}
{% macro row_taps(b, edge, fast) %}
{% set tag = b ~ '_' ~ edge ~ '_' ~ fast %}
    SET LR6 LR2 ; SET LR4 LR12 ; SET LR11 CR0 ;;
row_{{ tag }}:
    BLT.S LR6 CR0 skip_{{ tag }} ;;
    BGE.S LR6 {{ cr.v9 }} skip_{{ tag }} ;;
    SET LR9 LR4 ; SET LR8 CR0 {% if edge == 'left' %}; INC LR5 2{% endif %} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
channel_{{ tag }}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% set taps = [1,2] if edge == 'left' else ([0,1] if edge == 'right' else [0,1,2]) %}
{% for tap in taps %}
{% set last_tap = loop.last %}
{% for digit in range(1 if fast and tap < 2 else 2) %}
{% set advance = (2 if fast and tap < 2 else 1) + (2 if loop.last and last_tap and edge != 'mid' else 0) %}
    MULT.RC.VE LR0 {{ ['LR3','LR7','LR15'][tap] }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 {{ advance }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.last and last_tap %}; INC LR9 {{ in0_d2 }} ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} channel_{{ tag }}{% endif %} ;;
{% endfor %}
{% endfor %}
{% if edge == 'left' %}    DEC LR5 2 ;;{% endif %}
    B row_end_{{ tag }} ;;
skip_{{ tag }}:
    ADD LR5 LR5 {{ cr.offsets }} ;;
row_end_{{ tag }}:
    INC LR6 1 ; INC LR4 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.v11 }} row_{{ tag }} ;;
    B store_{{ b }}_{{ fast }} ;;
{% endmacro %}

{% if ob == 1 %}
    BEQ {{ qi }} {{ cr.e2 }}.L start_True ;;
{% endif %}
{% for fast in ([false,true] if ob == 1 else [false]) %}
start_{{ fast }}:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ; SET LR10 {{ cr.v10 }} ; DEC LR2 1 ;;
    DEC LR12 1 ; DEC LR10 1 ; SET LR13 {{ cr.v9 }} ;;
    DEC LR13 1 ;;
reuse_y_{{ fast }}:
    SET LR7 CR0 ; SET LR3 CR0 ; SET LR15 CR0 ;;
    DEC LR3 1 ; INC LR15 1 ;;
reuse_x_{{ fast }}:
    SET LR5 CR0 ;;
{% for b in range(ob) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
    BEQ LR7 CR0 left_{{ b }}_{{ fast }} ;;
    BEQ LR7 LR10 right_{{ b }}_{{ fast }} ;;
    {{ row_taps(b, 'mid', fast) }}
right_{{ b }}_{{ fast }}:
    {{ row_taps(b, 'right', fast) }}
left_{{ b }}_{{ fast }}:
    {{ row_taps(b, 'left', fast) }}
store_{{ b }}_{{ fast }}:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR7 1 ; INC LR3 1 ; INC LR15 1 ; BLT.S LR7 LR10 reuse_x_{{ fast }} ;;
    INC LR2 1 ; INC LR12 1 ;;
    BLT.S LR12 LR13 reuse_y_{{ fast }} ;;
    HALT ;;
{% endfor %}
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ;;
    {{ offset('LR2', -padding) }}
    {{ offset('LR12', -padding * chunks) }}
out_y:
    SET LR3 CR0 ; SET LR10 CR0 ;;
    {{ offset('LR3', -padding) }}
out_x:
    SET LR5 CR0 ;;
{% for b in range(ob) %}
    SET LR14 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    INC LR5 1 ; MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    SET LR6 LR2 ; SET LR4 LR12 ; SET LR11 CR0 ;;
ky_{{b}}:
    SET LR7 LR3 ; SET LR13 CR0 ;;
kx_{{b}}:
    BLT.S LR6 CR0 skip_{{b}} ;;
    BGE.S LR6 {{ cr.v9 }} skip_{{b}} ;;
    BLT.S LR7 CR0 skip_{{b}} ;;
    BGE.S LR7 {{ cr.v10 }} skip_{{b}} ;;
    SET LR9 LR4 ; SET LR15 LR7 ; SET LR8 CR0 ;;
{% if chunks > 1 %}
    SET LR0 CR0 ;; INC LR0 128 ;;
    BLT.S LR15 LR0 lane_{{b}} ;;
    DEC LR15 128 ; INC LR9 1 ;;
lane_{{b}}:
    SET LR0 CR0 ;;
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
ic_{{b}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; {{ offset('LR9', in0_d2 * chunks) }}
    MULT.RC.VE LR14 LR15 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} ic_{{b}} ;;
    B tap_end_{{b}} ;;
skip_{{b}}:
    {{ offset('LR5', 2 * in0_d1) }}
tap_end_{{b}}:
    INC LR7 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.v12 }} kx_{{b}} ;;
    INC LR6 1 ; INC LR11 1 ; {{ offset('LR4', chunks) }}
    BLT.S LR11 {{ cr.v11 }} ky_{{b}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR10 1 ; {{ offset('LR3', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d3) }}
    BLT.S LR10 LR15 out_x ;;
    {{ offset('LR12', stride * chunks) }}
    {{ offset('LR2', stride) }}
    SET LR15 CR0 ;; {{ offset('LR15', out0_d2 * stride - padding) }}
    BLT.S LR2 LR15 out_y ;;
    HALT ;;
{% endif %}

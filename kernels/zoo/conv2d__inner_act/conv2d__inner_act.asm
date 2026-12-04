{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% if in0_d3 <= 128 and stride == 1 and padding == 1 and kh == 3 and kw == 3 %}
{# Compact coefficient rows omit the residual digit on selected columns. #}
{% set compact = 2 if in0_d1 >= 128 and in0_d3 * 2 <= 128 and in0_d3 * 4 > 128 else (1 if in0_d1 >= 128 else 0) %}
{# A single activation load feeds all three horizontal taps.
   Use a constant zero at the edges, not padded data. #}
{% macro row_taps(tag, left, right) %}
    SET LR6 LR2 ; SET LR11 CR0 ;;
reuse_ky_{{tag}}:
    BLT.S LR6 CR0 reuse_skip_{{tag}} ;;
    BGE.S LR6 {{ cr.v9 }} reuse_skip_{{tag}} ;;
    SET LR9 LR6 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
reuse_ic_{{tag}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
{% for src in [left, 'LR7', right] %}
{% set last_tap = loop.last %}
{% for digit in range(1 if compact and 1 <= loop.index0 <= compact else 2) %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if last_tap and loop.last %}; INC LR9 {{ in0_d2 }} ; INC LR8 1 ; BLT.S LR8 {{ cr.v13 }} reuse_ic_{{tag}} {% endif %};;
{% endfor %}
{% endfor %}
    B reuse_next_{{tag}} ;;
reuse_skip_{{tag}}:
    ADD LR5 LR5 {{ cr.offsets }} ;;
reuse_next_{{tag}}:
    INC LR6 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.v11 }} reuse_ky_{{tag}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR10 {{ cr.v10 }} ; SET LR12 {{ cr.v9 }} ;;
    DEC LR10 1 ; DEC LR12 1 ;;
reuse_y:
    SET LR7 CR0 ;;
reuse_x:
    SET LR3 LR7 ; SET LR15 LR7 ; SET LR5 CR0 ;;
    DEC LR3 1 ; INC LR15 1 ;;
{% for b in range(ob) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
{% if in0_d3 > 1 %}
    BEQ LR7 CR0 reuse_left_{{b}} ;;
    BEQ LR7 LR10 reuse_right_{{b}} ;;
    {{ row_taps(b ~ '_mid', 'LR3', 'LR15') }}
    B reuse_store_{{b}} ;;
reuse_right_{{b}}:
    {{ row_taps(b ~ '_right', 'LR3', 'CR0') }}
    B reuse_store_{{b}} ;;
reuse_left_{{b}}:
    {{ row_taps(b ~ '_left', 'CR0', 'LR15') }}
{% else %}
    {{ row_taps(b ~ '_single', 'CR0', 'CR0') }}
{% endif %}
reuse_store_{{b}}:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.v10 }} reuse_x ;;
    INC LR2 1 ;;
    BLT.S LR2 LR12 reuse_y ;;
    HALT ;;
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

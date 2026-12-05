{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set blocks = (in0_d1 + 127) // 128 %}
{% macro adjust(reg, n) %}
{% for i in range(0, n | abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, (n | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro tap(half, y, x) %}
    SET LR8 LR14 ; SET LR9 LR7 ; SET LR10 LR13 ;;
{% if stride == 2 %}    ADD LR9 LR9 LR7 ;;{% endif %}
    {{ adjust('LR8', y - padding) }}
    {{ adjust('LR9', x - padding) }}
    BLT.S LR8 CR0 skip_{{half}}_{{y}}_{{x}} ;;
    BGE.S LR8 {{cr.input_hw}}.H skip_{{half}}_{{y}}_{{x}} ;;
    BLT.S LR9 CR0 skip_{{half}}_{{y}}_{{x}} ;;
    BGE.S LR9 {{cr.input_hw}}.L skip_{{half}}_{{y}}_{{x}} ;;
    {{ adjust('LR10', ((y-padding)*in0_d3 + x-padding)*blocks) }}
{% for b in range(blocks) %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ; INC LR12 1 ;;
    LD.MULT R0 LR12 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}} ; LD.MULT R0 LR12 {{cr.weights}} ; INC LR12 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR11 {{full}} ; INC LR10 1 ;;
{% endfor %}
    B end_{{half}}_{{y}}_{{x}} ;;
skip_{{half}}_{{y}}_{{x}}:
    {{ adjust('LR12', 2 * blocks) }}
end_{{half}}_{{y}}_{{x}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
tile:
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
{% for half in range(2) %}
    SET LR14 LR6 ; SET LR13 LR4 ; SET LR7 CR0 ;;
    SET LR11 CR0 ;;
{% if stride == 2 %}    ADD LR14 LR14 LR6 ;;{% endif %}
{% if half %}
    SET LR8 LR6 ;;
    INC LR8 1 ;;
    BGE.S LR8 {{cr.out0_d2}} skip_half_{{half}} ;;
    INC LR14 {{stride}} ; ADD LR13 LR13 {{cr.row_stride}} ;;
{% if stride == 2 %}    ADD LR13 LR13 {{cr.row_stride}} ;;{% endif %}
    INC LR11 {{out0_d3}} ;;
{% endif %}
pixel_{{half}}:
    SET LR12 LR5 ;;
{% for y in range(kh) %}{% for x in range(kw) %}{{ tap(half,y,x) }}{% endfor %}{% endfor %}
    INC LR7 1 ; INC LR11 1 ;;
    {{ adjust('LR13', stride * blocks) }}
    BLT.S LR7 {{cr.out0_d3}} pixel_{{half}} ;;
skip_half_{{half}}:
{% endfor %}
{% if out0_d2 % 2 %}
    SET LR8 LR6 ;;
    INC LR8 1 ;;
    BLT.S LR8 {{cr.out0_d2}} full_store ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.active}}.H {{qo}} {{cr.out0}} LR3 ;;
    B stored ;;
full_store:
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.active}}.L {{qo}} {{cr.out0}} LR3 ;;
stored:
    INC LR3 1 ; ADD LR4 LR4 {{cr.tile_step}} ; INC LR6 2 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{cr.tiles}} tile ;;
    {{ adjust('LR5', 1 + 2 * kh * kw * blocks) }}
    INC LR1 1 ;;
    BLT.S LR1 {{cr.out0_d1}} channel ;;
    HALT ;;

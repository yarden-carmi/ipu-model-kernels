    LD.LUT 0 {{cr.lut_exp2}} LR0 ;;
    INC LR1 1 ; LD.LUT 1 {{cr.lut_exp2}} LR1 ;;
    INC LR1 1 ; LD.LUT 2 {{cr.lut_exp2}} LR1 ;;
    INC LR1 1 ; LD.LUT 3 {{cr.lut_exp2}} LR1 ;;
    INC LR1 1 ; LD.LUT 4 {{cr.lut_exp2}} LR1 ;;
    SET LR1 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{cr.full}}.L {{cr.qf_out0}}.L {{cr.unit}} LR0 ;;
    LD.MULT R1 LR0 {{cr.unit}} ; INC LR2 128 ;;
{% if out0_d2 % 2 == 0 and out0_d3 <= 128 %}
    LD.MULT R0 LR1 {{cr.in0}} ; DEC LR4 1 ;;
{% macro fast(mask, prefetch, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
    MULT.EE LR2 {{cr.three}} 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}} {{cr.qf_out0}}.L {{cr.out0}} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}}{% endif %} {% if branch %}; INC LR3 1 ; BLT.S LR3 {{cr.fast_limit}} fast_group{% endif %} ;;
{% endmacro %}
{% set mask0 = cr.full ~ '.L' if out0_d3 * 2 >= 128 else cr.tail ~ '.L' %}
{% set mask1 = cr.tail ~ '.L' if out0_d3 * 2 > 128 else cr.zero ~ '.L' %}
{% if out0_d0 * out0_d1 * (out0_d2 // 2) > 1 %}
fast_group:
    {{fast(mask0, true)}}
    {{fast(mask1, true, true)}}
{% endif %}
    {{fast(mask0, true)}}
    {{fast(mask1, false)}}
    HALT ;;
{% else %}
{% macro item(mask) %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ;;
    MULT.EE LR2 {{cr.three}} 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}} {{cr.qf_out0}}.L {{cr.out0}} LR4 ; INC LR1 1 ;;
{% endmacro %}
group:
{% for i in range(((2 * out0_d3 + 255) // 256) * 2) %}
{% if i < (2 * out0_d3 + 127) // 128 - 1 %}
    {{item(cr.full ~ '.L')}}
{% elif i == (2 * out0_d3 + 127) // 128 - 1 %}
    {{item(cr.tail ~ '.L')}}
{% else %}
    {{item(cr.zero ~ '.L')}}
{% endif %}
{% endfor %}
    INC LR3 1 ; BLT.S LR3 {{cr.group_limit}} group ;;
    HALT ;;
{% endif %}

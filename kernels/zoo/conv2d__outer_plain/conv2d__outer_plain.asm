{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set cb = (in0_d1 + 127) // 128 %}
{% macro step(reg, n) %}
{% for i in range((n | abs) // 255) %}    {{ 'INC' if n >= 0 else 'DEC' }} {{ reg }} 255 ;;
{% endfor %}
{% if (n | abs) % 255 %}    {{ 'INC' if n >= 0 else 'DEC' }} {{ reg }} {{ (n | abs) % 255 }} ;;
{% endif %}
{% endmacro %}
{% macro tap(y,x) %}
    BLT.S LR8 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR8 {{cr.hw}}.H skip_{{y}}_{{x}} ;;
    BLT.S LR12 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR12 {{cr.hw}}.L skip_{{y}}_{{x}} ;;
    SET LR14 LR9 ;;
{% for c in range(cb) %}
    LD.MULT R0 LR14 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR11 {{cr.weights}} LR13 ;;
    MULT.RC.VV LR13 R0 0 LR13 {{cr.full}}.L {{qi}} ; AGG.SUM LR7 {{cr.full}}.L ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.weights}} LR13 ;;
    MULT.RC.VV LR13 R0 0 LR13 {{cr.full}}.L {{qi}} ; AGG.SUM LR7 {{cr.full}}.L ; INC LR11 1 ; INC LR14 1 ;;
{% endfor %}
    B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
    {{step('LR11', 2*cb)}}
end_{{y}}_{{x}}:
{% if x+1 < kw %}    INC LR12 1 ; {{step('LR9',cb)}}{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR10 CR0 ; SET LR13 CR0 ;;
    {{step('LR4',-padding*cb)}}
    {{step('LR10',-padding)}}
outer_x:
    SET LR1 CR0 ; SET LR3 CR0 ;;
outer_c:
    LD.MULT.CYCLIC LR3 {{cr.weights}} LR13 ;;
    MULT.RC.VE LR13 CR1 0 LR13 {{cr.full}}.L {{qi}} ; ACC.ADD.FIRST ;;
    SET LR11 LR3 ;;
    INC LR11 1 ;;
    LD.MULT.CYCLIC LR11 {{cr.weights}} LR13 ;;
    MULT.RC.VE LR13 CR1 0 LR13 {{cr.full}}.L {{qi}} ; ACC.ADD ;;
    SET LR5 CR0 ; SET LR6 LR4 ; SET LR7 CR0 ;;
    {{step('LR5',-padding)}}
    {{step('LR6',-padding*in0_d3*cb)}}
outer_y:
    SET LR8 LR5 ; SET LR9 LR6 ; SET LR11 LR3 ;;
    INC LR11 2 ;;
{% for y in range(kh) %}
    SET LR12 LR10 ;;
{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}
{% if y+1 < kh %}
    INC LR8 1 ;;
    {{step('LR9',(in0_d3-kw+1)*cb)}}
{% endif %}
{% endfor %}
    {{step('LR5',stride)}}
    {{step('LR6',stride*in0_d3*cb)}}
    INC LR7 1 ;;
    BLT.S LR7 {{cr.out_h}} outer_y ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.out_ds}}.L {{qo}} {{cr.out0}} LR2 ;;
    INC LR2 1 ; INC LR1 1 ;;
    {{step('LR3',2+2*kh*kw*cb)}}
    BLT.S LR1 {{cr.out_c}} outer_c ;;
    {{step('LR4',stride*cb)}}
    {{step('LR10',stride)}}
    INC LR0 1 ;;
    BLT.S LR0 {{cr.out_w}} outer_x ;;
    HALT ;;

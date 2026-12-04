{% set chunks = (in0_d1 + 127) // 128 %}
{% macro step(reg, n) %}
{% for i in range(0, n | abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{reg}} {{[255, (n | abs) - i] | min}} ;;
{% endfor %}
{% endmacro %}
{% macro tap(y,x) %}
    SET LR10 LR4 ; SET LR11 LR1 ; SET LR8 LR14 ;;
    {{step('LR10', y)}} {{step('LR11', x)}} {{step('LR8', (y * in0_d3 + x) * chunks)}}
    BLT.S LR10 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR10 {{cr.hw}}.H skip_{{y}}_{{x}} ;;
    BLT.S LR11 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR11 {{cr.hw}}.L skip_{{y}}_{{x}} ;;
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR0 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR9 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 {% if not loop.last %}; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{cr.in0}} LR0{% endif %} ;;
{% endfor %}
    B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
    {{step('LR9', chunks)}}
end_{{y}}_{{x}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ;;
    {{step('LR1', -padding)}} {{step('LR5', -padding * (in0_d3 + 1) * chunks)}}
ox:
    SET LR2 CR0 ; SET LR6 CR0 ;;
oc:
    LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ; SET LR4 CR0 ; SET LR7 CR0 ; SET LR14 LR5 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR6 1 ;;
    {{step('LR4', -padding)}}
oy:
    SET LR9 LR6 ;;
{% for y in range(kh) %}{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}{% endfor %}
    INC LR7 1 ; {{step('LR4', stride)}} {{step('LR14', stride * in0_d3 * chunks)}}
    BLT.S LR7 {{cr.oh}} oy ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    SET LR6 LR9 ; INC LR2 1 ;;
    INC LR3 1 ;;
    BLT.S LR2 {{cr.co}} oc ;;
    {{step('LR5', stride * chunks)}}
    {{step('LR1', stride)}}
    BLT.S LR1 {{cr.xend}} ox ;;
    HALT ;;

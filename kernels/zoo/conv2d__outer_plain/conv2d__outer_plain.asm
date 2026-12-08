{% set chunks = (in0_d1 + 127) // 128 %}
{% macro step(r,n) %}
{% for i in range(0,n|abs,255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-i]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro tap(y,x) %}
    SET LR11 LR4 ; SET LR12 LR0 ; SET LR13 LR10 ;;
    {{ step('LR11',y-padding) }}
    {{ step('LR12',x-padding) }}
    {{ step('LR13',((y-padding)*in0_d3+x-padding)*chunks) }}
    BLT.S LR11 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR11 {{cr.input_hw}}.H skip_{{y}}_{{x}} ;;
    BLT.S LR12 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR12 {{cr.input_hw}}.L skip_{{y}}_{{x}} ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR15 ;;
{% for chunk in range(chunks) %}
    {% if not loop.first %}LD.MULT.CYCLIC LR9 {{cr.weights}} LR15 ;;{% endif %}
    LD.MULT R0 LR13 {{cr.in0}} ;;
    MULT.RC.VV LR15 R0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.full}}.L ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR15 ;;
    MULT.RC.VV LR15 R0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.full}}.L ; INC LR9 1 {% if not loop.last %}; INC LR13 1{% else %}; B end_{{y}}_{{x}}{% endif %} ;;
{% endfor %}
skip_{{y}}_{{x}}:
    {{ step('LR9',2*chunks) }}
end_{{y}}_{{x}}:
{% endmacro %}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR7 CR0 ;;
    SET LR15 CR0 ;;
oy:
    SET LR0 CR0 ; SET LR10 LR7 ;;
block:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    MULT.VE LR15 CR0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
pixel:
    SET LR1 CR0 ; SET LR8 CR0 ;;
oc:
    SET LR9 LR8 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.one}}.L ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.one}}.L ; INC LR9 1 ;;
{% for y in range(kh) %}{% for x in range(kw) %}{{ tap(y,x) }}{% endfor %}{% endfor %}
{% if 2*(1+kh*kw*chunks) <= 255 %}
    INC LR5 1 ; INC LR1 1 ; INC LR8 {{2*(1+kh*kw*chunks)}} ;;
{% else %}
    INC LR5 1 ; INC LR1 1 ;;
    {{ step('LR8',2*(1+kh*kw*chunks)) }}
{% endif %}
{% if out0_d1 > 128 %}
    BLT.S LR5 {{cr.limit}} no_full ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ; SET LR5 CR0 ;;
    MULT.VE LR15 CR0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
no_full:
{% endif %}
    BLT.S LR1 {{cr.count}} oc ;;
    INC LR6 1 ; INC LR0 {{stride}} ;;
    {{ step('LR10',stride*chunks) }}
    BGE.S LR0 {{cr.ends}}.H finish_block ;;
    BLT.S LR6 {{cr.pack}} pixel ;;
finish_block:
{% if out0_d1 <= 128 or out0_d1 % 128 != 0 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ;;
{% endif %}
    BLT.S LR0 {{cr.ends}}.H block ;;
    INC LR4 {{stride}} ;;
    {{ step('LR7',stride*chunks*in0_d3) }}
    BLT.S LR4 {{cr.ends}}.L oy ;;
    HALT ;;

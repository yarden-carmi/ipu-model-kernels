{% set chunks = (in0_d1 + 127) // 128 %}
{% macro step(r,n) %}
{% for i in range(0,n|abs,255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-i]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro tap(y,x) %}
    SET LR11 LR4 ; SET LR12 LR0 ; SET LR13 LR10 ;;
    {% set delta = ((y-padding)*in0_d3+x-padding)*chunks %}
    {% if y != padding and x != padding and delta != 0 and delta|abs <= 255 %}
    {{ 'INC' if y > padding else 'DEC' }} LR11 {{ (y-padding)|abs }} ; {{ 'INC' if x > padding else 'DEC' }} LR12 {{ (x-padding)|abs }} ; {{ 'INC' if delta > 0 else 'DEC' }} LR13 {{ delta|abs }} ;;
    {% elif y != padding and x != padding %}
    {{ 'INC' if y > padding else 'DEC' }} LR11 {{ (y-padding)|abs }} ; {{ 'INC' if x > padding else 'DEC' }} LR12 {{ (x-padding)|abs }} ;;
    {{ step('LR13',delta) }}
    {% else %}
    {{ step('LR11',y-padding) }}
    {{ step('LR12',x-padding) }}
    {{ step('LR13',delta) }}
    {% endif %}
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
{% if out0_d2 <= 128 %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    SET LR15 CR0 ;;
packed_oc:
    SET LR0 CR0 ; SET LR7 CR0 ;;
packed_block:
    SET LR5 CR0 ;;
    MULT.VE LR15 CR0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
packed_x:
    SET LR4 CR0 ; SET LR10 LR7 ;;
packed_pixel:
    SET LR9 LR8 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.one}}.L ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.one}}.L ; INC LR9 1 ;;
{% for y in range(kh) %}{% for x in range(kw) %}{{ tap(y,x) }}{% endfor %}{% endfor %}
    INC LR5 1 ; INC LR4 {{stride}} ;;
    {{ step('LR10',stride*chunks*in0_d3) }}
    BLT.S LR4 {{cr.ends}}.L packed_pixel ;;
    INC LR0 {{stride}} ;;
    {{ step('LR7',stride*chunks) }}
    BGE.S LR0 {{cr.ends}}.H packed_last ;;
    BLT.S LR5 {{cr.limit}} packed_x ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ; B packed_block ;;
packed_last:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ; INC LR1 1 ;;
    {{ step('LR8',2*(1+kh*kw*chunks)) }}
    BLT.S LR1 {{cr.count}} packed_oc ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
    SET LR15 CR0 ;;
oy:
    SET LR1 CR0 ; SET LR8 CR0 ; SET LR3 LR2 ;;
oc:
    SET LR4 CR0 ; SET LR10 LR7 ;;
block:
    SET LR5 CR0 ;;
    MULT.VE LR15 CR0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
pixel:
    SET LR9 LR8 ; LD.MULT.CYCLIC LR8 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.one}}.L ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.weights}} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR5 {{cr.one}}.L ; INC LR9 1 ;;
{% for y in range(kh) %}{% for x in range(kw) %}{{ tap(y,x) }}{% endfor %}{% endfor %}
{% if stride*chunks*in0_d3 <= 255 %}
    INC LR5 1 ; INC LR4 {{stride}} ; INC LR10 {{stride*chunks*in0_d3}} ;;
{% else %}
    INC LR5 1 ; INC LR4 {{stride}} ;;
    {{ step('LR10',stride*chunks*in0_d3) }}
{% endif %}
    BGE.S LR4 {{cr.ends}}.L last_block ;;
    BLT.S LR5 {{cr.limit}} pixel ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ; B block ;;
last_block:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    {{ step('LR3',out0_d3*((out0_d2+127)//128)-((out0_d2+127)//128)+1) }}
    INC LR1 1 ;
    {{ step('LR8',2*(1+kh*kw*chunks)) }}
    BLT.S LR1 {{cr.count}} oc ;;
    INC LR0 {{stride}} ;;
    {{ step('LR2',(out0_d2+127)//128) }}
    {{ step('LR7',stride*chunks) }}
    BLT.S LR0 {{cr.ends}}.H oy ;;
    HALT ;;
{% endif %}

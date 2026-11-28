{% set chunks = (in0_d1 + 127) // 128 %}
{% macro step(reg, n) %}
{% if n >= 0 %}{% for i in range(0,n,255) %}INC {{reg}} {{[255,n-i]|min}} ;;{% endfor %}
{% else %}{% for i in range(0,-n,255) %}DEC {{reg}} {{[255,-n-i]|min}} ;;{% endfor %}{% endif %}
{% endmacro %}
{% macro tap(ky,kx) %}
 SET LR14 LR11 ; SET LR15 LR12 ; SET LR8 LR5 ;;
 {% if ky %}INC LR14 {{ky}} ;;{% endif %}
 {% if kx %}INC LR15 {{kx}} ;;{% endif %}
 BLT.S LR14 CR0 skip_{{ky}}_{{kx}} ;;
 BGE.S LR14 {{cr.in0_d2}} skip_{{ky}}_{{kx}} ;;
 BLT.S LR15 CR0 skip_{{ky}}_{{kx}} ;;
 BGE.S LR15 {{cr.in0_d3}} skip_{{ky}}_{{kx}} ;;
 {{step('LR8',(ky*in0_d3+kx)*chunks)}}
 {% for c in range(chunks) %}
 LD.MULT R0 LR8 {{cr.in0}} ;;
 LD.MULT.CYCLIC LR9 {{cr.weights}} LR0 ; INC LR8 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR2 {{cr.full}}.L ; INC LR9 1 ;;
 {% endfor %}
 B done_{{ky}}_{{kx}} ;;
skip_{{ky}}_{{kx}}:
 INC LR9 {{chunks}} ;;
done_{{ky}}_{{kx}}:
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR6 CR0 ;;
 SET LR7 CR0 ;;
channel:
 SET LR4 CR0 ; SET LR13 CR0 ; SET LR12 CR0 ;;
 DEC LR12 {{padding}} ;;
xloop:
 SET LR3 CR0 ; SET LR11 CR0 ; SET LR5 CR0 ;;
 DEC LR11 {{padding}} ;;
 {# input row at x coordinate LR12 and y=-padding #}
 SET LR5 LR12 ;;
 {% if chunks > 1 %}
 SET LR5 CR0 ;;
 {% for c in range(chunks) %}ADD LR5 LR5 LR12 ;;{% endfor %}
 {% endif %}
 {{step('LR5',-padding*in0_d3*chunks)}}
yloop:
 SET LR9 LR7 ;;
 LD.MULT R0 LR9 {{cr.weights}} ;;
 INC LR9 1 ;;
 MULT.EE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR2 {{cr.one}}.L ;;
 {% for y in range(kh) %}{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}{% endfor %}
 INC LR2 1 ; INC LR3 1 ; INC LR11 {{stride}} ;;
 {{step('LR5',stride*in0_d3*chunks)}}
 SET LR14 CR0 ;;
 INC LR14 128 ;;
 BLT.S LR2 LR14 no_store ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
 INC LR1 1 ; SET LR2 CR0 ;;
no_store:
 BLT.S LR3 {{cr.out0_d2}} yloop ;;
 INC LR4 1 ; INC LR13 1 ; INC LR12 {{stride}} ;;
 SET LR14 CR0 ;;
 INC LR14 16 ;;
 BGE.S LR4 {{cr.out0_d3}} group_end ;;
 BLT.S LR13 LR14 xloop ;;
group_end:
 BEQ LR2 CR0 group_full ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
 INC LR1 1 ; SET LR2 CR0 ;;
group_full:
 SET LR13 CR0 ;;
 BLT.S LR4 {{cr.out0_d3}} xloop ;;
 INC LR6 1 ;;
 {{step('LR7',1+kh*kw*chunks)}}
 BLT.S LR6 {{cr.out0_d1}} channel ;;
 HALT ;;

{% set chunks = (cin + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro adjust(reg, n) %}
{% for i in range(0, n|abs, 255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, n|abs-i]|min }} ;;
{% endfor %}
{% endmacro %}
channel:
 SET LR2 CR0 ; SET LR3 CR0 ;;
 {{ adjust('LR3', -padding * (w + 1) * chunks) }}
 {{ adjust('LR10', -padding) }}
yloop:
 SET LR8 LR7 ;;
 LD.MULT.CYCLIC LR8 {{ cr.weights }} LR15 ;;
 INC LR8 1 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR15 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{ full }} {{ q }} ; ACC.ADD ; SET LR5 CR0 ; SET LR4 LR3 ; SET LR12 CR0 ;;
 {{ adjust('LR12', -padding) }}
xloop:
 SET LR8 LR7 ; SET LR6 LR4 ;;
 INC LR8 1 ;;
 {% for ky in range(kh) %}
 SET LR11 LR10 ;;
 {% if ky %}INC LR11 {{ ky }} ;;{% endif %}
 BLT.S LR11 CR0 skip_y_{{ky}} ;;
 BGE.S LR11 {{ cr.hw }}.L skip_y_{{ky}} ;;
 {% for kx in range(kw) %}
 SET LR11 LR12 ;;
 {% if kx %}INC LR11 {{ kx }} ;;{% endif %}
 BLT.S LR11 CR0 skip_{{ky}}_{{kx}} ;;
 BGE.S LR11 {{ cr.hw }}.H skip_{{ky}}_{{kx}} ;;
 {% for c in range(chunks) %}
 LD.MULT R0 LR6 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR8 {{ cr.weights }} LR15 ; INC LR8 1 ;;
 MULT.RC.VV LR15 R0 0 LR15 {{ full }} {{ q }} ; AGG.SUM LR5 {{ full }} ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR15 ; INC LR8 1 ;;
 MULT.RC.VV LR15 R0 0 LR15 {{ full }} {{ q }} ; AGG.SUM LR5 {{ full }} ; INC LR6 1 ;;
 {% endfor %}
 B next_{{ky}}_{{kx}} ;;
 skip_{{ky}}_{{kx}}:
 INC LR8 {{ 2 * chunks }} ; INC LR6 {{ chunks }} ;;
 next_{{ky}}_{{kx}}:
 {% endfor %}
 B next_y_{{ky}} ;;
 skip_y_{{ky}}:
 INC LR8 {{ 2 * chunks * kw }} ;;
 {{ adjust('LR6', chunks * kw) }}
 next_y_{{ky}}:
 {{ adjust('LR6', (w - kw) * chunks) }}
 {% endfor %}
 INC LR5 1 ; INC LR4 {{ stride * chunks }} ; INC LR12 {{ stride }} ;;
 BLT.S LR5 {{ cr.out0_d3 }} xloop ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
 INC LR0 1 ; INC LR2 1 ; ADD LR3 LR3 {{ cr.ystep }} ;;
 INC LR10 {{ stride }} ;;
 BLT.S LR2 {{ cr.out0_d2 }} yloop ;;
 SET LR10 CR0 ; ADD LR7 LR7 {{ cr.wstep }} ; INC LR1 1 ;;
 BLT.S LR1 {{ cr.cout }} channel ;;
 HALT ;;

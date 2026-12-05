{% set q = cr.qf_gamma ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% macro scalar(op='ADD',first=false,imm='CR1',fmt=q) %}
 MULT.VE LR0 {{ imm }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{% endmacro %}
{% macro mac(slot,first=false) %}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if first %}.FIRST{% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 {% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;{% endfor %}
 SET LR0 CR0 ; INC LR3 128 ;;
 SET LR4 LR3 ;;
 INC LR4 128 ;;
 SET LR8 LR4 ;;
 INC LR8 128 ;;
 SET LR13 {{ cr.K }} ;;
 DEC LR13 1 ; SET LR15 CR0 ; SET LR14 CR0 ;;
 INC LR15 32 ; INC LR14 9 ;;
row_loop:
 ADD LR6 LR2 LR13 ; SET LR5 LR2 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 MULT.VE LR0 {{ cr.norm_scalar }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
 MULT.VE LR0 {{ cr.norm_scalar }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR9 LR15 ; SET LR7 LR15 ;;
 MULT.VE LR0 {{ cr.norm_scalar }} 0 LR0 {{ full }} {{ iq }} ; AGG.SUM LR0 {{ full }} ;;
 ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR0 ; SET LR1 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.epsilon }} LR4 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR1 ; DEC LR7 1 ; SET LR5 LR2 ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
 {% for chunk in range(3) %}
 {% if loop.first %}LD.MULT R0 LR5 {{ cr.in0 }} ;;{% endif %}
 {{ scalar(first=true,fmt=iq) }} ; INC LR7 2 ;;
 {% for slot in ['LR0'] %}
 MULT.RC.VE {{ slot }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR9{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR7{% if not loop.last %} ; INC LR9 2 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% else %} ; SET LR9 LR15 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% endif %} ;;
 {% endfor %}
 {% for chunk in range(3) %}
 MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ full }}{% if not loop.last %} ; INC LR9 2 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0{% else %} ; SET LR11 CR0{% endif %} ;;
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ tail }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.crow }} LR4 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 MULT.RC.VE LR4 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR1 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.crow }} LR3 ;;
 MULT.RC.VE LR3 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR0 {{ cr.epsilon }} ;;
 {{ scalar() }} ; SET LR1 LR14 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R0 LR11 {{ cr.gamma }} ;;
 SET LR5 LR2 ; SET LR9 LR15 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR4 ;;
 {% for chunk in range(3) %}
 {% for i in range(2) %}
 {{ mac('LR4',loop.first) }}
 {% if loop.first %} ; LD.MULT R0 LR10 {{ cr.gamma }} ; ADD LR10 LR11 {{ cr.K }}
 {% else %} ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8 ; SET LR1 LR14 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1{% endif %} ;;
 {% endfor %}
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ scalar('SUB') }} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR1 ; LD.MULT R1 LR14 {{ cr.tmp }} ;;
 {% for i in range(2) %}
 {% for reg in (['R1','R0'] if i == 0 else ['R1']) %}
 MULT.RC.VV LR8 {{ reg }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %}{% if loop.first and i == 0 %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% elif loop.last and i == 0 %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR8{% elif loop.last and i == 1 %} ; INC LR9 1 ; SET LR10 LR11 ; LD.MULT R0 LR10 {{ cr.beta }}{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {% for i in range(2) %}
 {{ scalar() }}{% if not loop.last %} ; ADD LR10 LR10 {{ cr.K }} ; LD.MULT R0 LR10 {{ cr.beta }}{% if chunk %} ; INC LR5 1{% if chunk == 2 %} ; ADD LR2 LR6 CR1{% endif %}{% endif %}{% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% if chunk < 2 %} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.gamma }}{% else %} ; BLT.S LR2 LR12 row_loop{% endif %}{% endif %} ;;
 {% endfor %}
 {% endfor %}
 HALT ;;

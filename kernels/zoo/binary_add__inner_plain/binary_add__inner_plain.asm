{% if 1 < (in0_d2 + 127) // 128 <= 32 %}
{% macro chunk(last, final_row=false) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR4 {{ cr.in1 }} ; SET LR5 LR1 ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail ~ '.L' if last else 'CR15.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 {% if not (last and final_row) %}; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %}{% if last and not final_row %}; SET LR4 CR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.penultimate_row }} row_fast {% elif not last %}; INC LR4 1 {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.last_row }} CR0 final_row ;;
row_fast:
{% for i in range((in0_d2 + 127) // 128) %}{{ chunk(loop.last) }}{% endfor %}
final_row:
{% for i in range((in0_d2 + 127) // 128) %}{{ chunk(loop.last, true) }}{% endfor %}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR2 128 ; SET LR3 CR0 ;;
row:
    SET LR4 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.last_chunk }} CR0 last ;;
chunk:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR4 {{ cr.in1 }} ; SET LR5 LR1 ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR4 1 ; BLT.S LR4 {{ cr.penultimate_chunk }} chunk ;;
last:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR4 {{ cr.in1 }} ; SET LR5 LR1 ; INC LR1 1 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_row }} row ;;
    HALT ;;
{% endif %}

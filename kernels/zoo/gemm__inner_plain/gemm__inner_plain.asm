    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    INC LR3 128 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.w }} LR3 ;;
row:
    SET LR5 CR1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
output:
    LD.MULT R0 LR5 {{ cr.w }} ; SET LR8 LR1 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.full }}.L ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; SET LR9 CR0 ; INC LR5 1 ;;
{% if (k + 127) // 128 <= 32 %}
{% for i in range((k + 127) // 128) %}
    LD.MULT R0 LR5 {{ cr.w }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR5 1 {% if not loop.last %}; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0{% else %}; INC LR6 1 ; BEQ LR6 {{ cr.nm1 }} store_tail{% endif %} ;;
{% endfor %}
{% else %}
chunk:
    LD.MULT R0 LR5 {{ cr.w }} ; INC LR9 1 ;;
    INC LR5 1 ; BEQ LR9 {{ cr.pitch }} last_chunk ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; B chunk ;;
last_chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR6 1 ; BEQ LR6 {{ cr.nm1 }} store_tail ;;
{% endif %}
    INC LR7 1 ; BLT.S LR7 {{ cr.tlast }} output ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR7 CR0 ; B output ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR1 LR1 {{ cr.pitch }} ; INC LR4 1 ; BLT.S LR4 {{ cr.d0m1 }} row ;;
    HALT ;;

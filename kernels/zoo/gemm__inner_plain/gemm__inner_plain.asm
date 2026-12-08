    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR11 CR0 ;;
    SET LR12 {{ cr.batches }} ;;
batch:
    SET LR6 {{ cr.minusone }} ; SET LR10 {{ cr.n }} ;;
channel:
    SET LR8 LR11 ; SET LR9 {{ cr.rows }} ;;
tile:
    SET LR4 LR6 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR3 {{ cr.minusone }} ;;
row:
    SET LR2 LR8 ; SET LR4 LR6 ; INC LR3 1 ;;
    INC LR4 1 ;;
{% if (k + 127) // 128 > 32 %}
    SET LR7 {{ cr.allchunks }} ;;
chunk:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; INC LR2 1 ; DEC LR7 1 ; BNE LR7 CR1 chunk ;;
{% else %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for block in range((k + 127) // 128) %}
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L{% if not loop.last %} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
{% endfor %}
{% endif %}
    ADD LR8 LR8 {{ cr.rowchunks }} ; DEC LR9 1 ; BEQ LR9 CR1 final_tile ;;
    BLT.S LR3 {{ cr.last_full }} row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
final_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    SET LR6 LR4 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    SET LR11 LR8 ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;

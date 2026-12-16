    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR6 CR0 ;;
    INC LR6 {{ (n + 127) // 128 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR8 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% if k // 128 %}
    SET LR7 {{ cr.fullchunks }} ;;
chunk:
    SET LR3 {{ cr.minusone }} ;;
loop_k:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR3 {{ cr.last_lane }} loop_k ;;
    INC LR2 1 ; DEC LR7 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BNE LR7 CR1 chunk ;;
{% endif %}
{% if k % 128 %}
    SET LR3 {{ cr.minusone }} ; SET LR9 {{ cr.minusone }} ;;
{% for i in range(((k % 128) + 14) // 15) %}
    INC LR9 {{ [15, (k % 128) - i * 15] | min }} ;;
{% endfor %}
    DEC LR9 1 ;;
tail_k:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR3 LR9 tail_k ;;
{% endif %}
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; ADD LR8 LR8 {{ cr.width }} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    SET LR6 {{ cr.stride }} ;;
    BEQ LR6 CR0 done ;;
    SET LR4 {{ cr.slot }} ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
padding:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR6 1 ;;
    BNE LR6 CR0 padding ;;
done:
    HALT ;;

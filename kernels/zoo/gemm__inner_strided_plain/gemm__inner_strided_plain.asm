{% if n == 64 and k % 2 == 0 %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
    SET LR3 CR0 ; SET LR10 {{ cr.rows }} ; SET LR11 CR0 ;;
    INC LR11 64 ;;
row_pair:
    SET LR4 {{ cr.minusone }} ; SET LR2 LR8 ; SET LR7 {{ cr.pair_count }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
pair_k:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.stride }} ;;
    MULT.RC.VE LR11 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.stride }} ; DEC LR7 1 ; BNE LR7 CR1 pair_k ;;
pair_done:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR3 1 ; DEC LR10 1 ;;
    BLT.S LR3 {{ cr.slot }} pair_next ;;
    SET LR3 CR0 ; INC LR8 1 ;;
pair_next:
    BNE LR10 CR0 row_pair ;;
    HALT ;;
{% else %}
{# Traverse the transposed view: successive k elements are 4096 stored
   elements apart; output channels remain vectorized. #}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
    SET LR3 CR0 ; SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR6 {{ (n + 127) // 128 }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR2 LR8 ; SET LR7 {{ cr.k }} ;;
loop_k:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.stride }} ; DEC LR7 1 ; BNE LR7 CR1 loop_k ;;
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR3 1 ; DEC LR10 1 ;;
    BLT.S LR3 {{ cr.slot }} next_row ;;
    SET LR3 CR0 ; INC LR8 1 ;;
next_row:
    BNE LR10 CR0 row ;;
    HALT ;;
{% endif %}

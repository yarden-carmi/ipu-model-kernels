{# The packed input is traversed in logical row-major order.  Each dot
   writes its reduction directly into the corresponding output lane. #}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
channel:
    SET LR12 {{ cr.mtiles }} ; SET LR13 CR0 ;;
{% if in0_d2 % 2 and in0_d3 == 64 %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
{% endif %}
tile:
    LD.MULT R0 LR10 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR14 {{ cr.lanes }} ; BEQ LR12 CR1 last_tile ;;
    B rows_start ;;
last_tile:
    SET LR14 {{ cr.lastlanes }} ;;
rows_start:
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
row:
    SET LR4 LR10 ; SET LR5 {{ cr.chunks }} ; INC LR15 1 ;;
    INC LR4 1 ;;
chunk:
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR0 ;;
{% if in0_d2 % 2 and in0_d3 == 64 %}
    LD.MULT R0 LR4 {{ cr.w }} ;;
    INC LR4 1 ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR15 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.w }} ;;
    INC LR4 1 ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR15 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.w }} ;;
    INC LR4 1 ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR15 {{ cr.full }}.L ; INC LR6 1 ;;
    BEQ LR7 CR0 low_half ;;
    SET LR7 CR0 ; INC LR13 1 ; B half_done ;;
low_half:
    INC LR7 64 ;;
half_done:
    BNE LR6 {{ cr.in0_d2 }} head_done ;;
    SET LR6 CR0 ;;
    BEQ LR7 CR0 head_done ;;
    SET LR7 CR0 ; INC LR13 1 ;;
head_done:
    DEC LR5 1 ; BNE LR5 CR1 chunk ;;
{% else %}
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR13 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR15 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR15 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR15 {{ cr.full }}.L ; INC LR4 1 ; DEC LR5 1 ; BNE LR5 CR1 chunk ;;
{% endif %}
    DEC LR14 1 ; BNE LR14 CR1 row ;;
    BEQ LR12 CR1 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; DEC LR12 1 ;;
    INC LR11 1 ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; ADD LR10 LR10 {{ cr.wstep }} ;;
    INC LR11 1 ;;
    BNE LR11 {{ cr.outrows }} channel ;;
    HALT ;;

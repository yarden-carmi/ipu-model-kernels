{% set f = cr.full ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
channel:
    SET LR5 CR0 ; SET LR7 CR0 ; SET LR9 LR2 ;;
tile:
    SET LR6 CR0 ; SET LR8 {{ cr.rows }} ; SUB LR8 LR8 LR7 ;;
    SET LR15 CR0 ;; INC LR15 128 ;;
    BLT.S LR8 LR15 row ;;
    SET LR8 LR15 ;;
row:
    SET LR10 LR5 ; SET LR11 LR4 ; SET LR12 CR0 ;;
    LD.MULT R0 LR11 {{ cr.w }} ;; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ f }} ; INC LR10 1 ; INC LR11 1 ;;
{% if (s0_k + 127) // 128 > 1 %}
    SET LR12 CR0 ;; INC LR12 {{ (s0_k + 127) // 128 - 1 }} ;;
dot:
    LD.MULT R0 LR11 {{ cr.w }} ;; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ f }} ; INC LR10 1 ; INC LR11 1 ; DEC LR12 1 ; BNE LR12 CR1 dot ;;
{% endif %}
    LD.MULT R0 LR2 {{ cr.b }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ;;
    LD.MULT R0 LR9 {{ cr.c }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ f }} {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.one }}.L ;;
    INC LR6 1 ; ADD LR9 LR9 {{ cr.channels }} ; INC LR7 1 ;;
    INC LR5 {{ (s0_k + 127) // 128 }} ; BLT.S LR6 LR8 row ;;
    BLT.S LR7 {{ cr.rows }} full_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B next_channel ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B tile ;;
next_channel:
    INC LR4 {{ (s0_k + 127) // 128 }} ; INC LR3 1 ;;
    SET LR15 CR0 ;; INC LR15 128 ;;
    BLT.S LR3 LR15 same_chunk ;;
    SET LR3 CR0 ; INC LR2 1 ;;
same_chunk:
    BLT.S LR2 {{ cr.channels }} channel ;;
    HALT ;;

{# Vectorise over the query rows. The RHS holds each column's K values
   in a lane row, so its scalar is reused for all 128 query rows. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.group_b_extra }} ;;
    SET LR3 CR0 ; SET LR13 LR15 ;;
    DEC LR3 1 ; SET LR14 CR0 ;;
    INC LR14 127 ;;
group:
    SET LR4 {{ cr.in0_d1 }} ;;
head:
    SET LR5 {{ cr.n }} ;;
column:
    SET LR6 {{ cr.arows }} ; SET LR12 CR0 ;;
tile:
    ADD LR7 LR1 LR12 ; SET LR8 LR2 ; SET LR9 {{ cr.k }} ;;
    SUB LR7 LR7 {{ cr.arows }} ;;
    SET LR10 CR0 ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.arows }} ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR9 1 ; BEQ LR9 CR1 finish ;;
{% if k <= 128 %}
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.arows }} ;;
    SET LR11 CR1 ;;
    INC LR11 1 ; BEQ LR9 CR1 short_last ;;
short_loop:
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.arows }} ; INC LR10 1 ; DEC LR9 1 ; BNE LR9 LR11 short_loop ;;
short_last:
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ;;
{% else %}
    INC LR10 1 ;;
loop:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; ADD LR7 LR7 {{ cr.arows }} ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ; BEQ LR9 CR1 finish ;;
    INC LR10 1 ; BLT.S LR10 LR14 loop ;;
    SET LR10 CR0 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in1 }} ; B loop ;;
{% endif %}
finish:
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR12 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; ADD LR2 LR2 {{ cr.brows }} ; DEC LR5 1 ; BNE LR5 CR1 column ;;
    ADD LR1 LR1 {{ cr.head_a }} ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    ADD LR2 LR2 {{ cr.group_b_extra }} ; DEC LR13 1 ; BNE LR13 CR1 group ;;
    HALT ;;

{# A is stored [batch,k,m], with m in lanes. B packs 64 batches
   into each row, each batch contributing k consecutive lanes. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR12 CR0 ; DEC LR2 1 ;;
    INC LR12 64 ;;
    SET LR5 {{ cr.groups }} ; SET LR6 CR0 ; SET LR7 CR0 ;;
batch:
    SET LR8 LR3 ; SET LR9 {{ cr.n }} ;;
column:
    LD.MULT R0 LR8 {{ cr.in1 }} ; SET LR10 LR1 ; SET LR11 LR6 ; SET LR13 {{ cr.k }} ;;
    DEC LR11 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
{% if k > 1 %}
    MULT.RC.VE LR0 LR11 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR10 1 ; INC LR11 1 ; DEC LR13 2 ;;
{% if k > 2 %}
dot:
    MULT.RC.VE LR0 LR11 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR10 1 ; INC LR11 1 ; DEC LR13 1 ; BNE LR13 CR1 dot ;;
{% endif %}
    MULT.RC.VE LR0 LR11 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ;;
{% else %}
    MULT.RC.VE LR0 LR11 0 LR7 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR8 LR8 {{ cr.rhs_step }} ; DEC LR9 1 ; BNE LR9 CR1 column ;;
    ADD LR1 LR1 {{ cr.k }} ; ADD LR6 LR6 {{ cr.k }} ; INC LR4 1 ;;
    DEC LR5 1 ;;
    BLT.S LR4 LR12 next_batch ;;
    SET LR4 CR0 ; SET LR6 CR0 ; INC LR3 1 ;;
next_batch:
    BNE LR5 CR0 batch ;;
    HALT ;;

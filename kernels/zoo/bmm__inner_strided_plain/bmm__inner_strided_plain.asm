    SET LR8 {{ cr.groups }} ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR10 CR0 ; SET LR14 CR0 ; SET LR0 CR0 ;;
    INC LR14 128 ;;
batch:
    SET LR9 {{ cr.n }} ; SET LR6 CR0 ; SET LR13 CR0 ;;
column:
    SET LR5 {{ cr.achunks }} ; SET LR3 LR1 ;;
chunk:
    ADD LR4 LR7 LR13 ; SET LR11 {{ cr.k }} ; SET LR12 LR3 ;;
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
{% if k == 2 %}
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.nblocks }} ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.in1 }} ; ADD LR12 LR12 {{ cr.achunks }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    {# Each reduction step loads two independently addressed input rows. #}
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR4 LR4 {{ cr.nblocks }} ; ADD LR12 LR12 {{ cr.achunks }} ; DEC LR11 1 ; BEQ LR11 CR1 finish ;;
dot:
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.nblocks }} ; ADD LR12 LR12 {{ cr.achunks }} ; DEC LR11 1 ; BNE LR11 CR1 dot ;;
{% endif %}
finish:
    BEQ LR5 CR1 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR3 1 ; DEC LR5 1 ;;
    INC LR10 1 ; B chunk ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR6 1 ; DEC LR9 1 ;;
    INC LR10 1 ; BEQ LR9 CR0 next_batch ;;
    BLT.S LR6 LR14 column ;;
    SET LR6 CR0 ; INC LR13 1 ; B column ;;
next_batch:
    ADD LR1 LR1 {{ cr.abatch }} ; ADD LR7 LR7 {{ cr.rhsbatch }} ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
    HALT ;;

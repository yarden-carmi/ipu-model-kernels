{# Query lanes hold alternating features in separate rows.  Stream the
   transposed keys on the output lanes, using both query rows as scalars. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; DEC LR2 1 ; SET LR14 CR0 ;;
batch:
    SET LR4 {{ cr.m }} ; SET LR5 LR0 ;;
row:
    SET LR6 {{ cr.ntiles }} ; SET LR7 LR1 ; ADD LR9 LR5 LR15 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    LD.MULT R1 LR9 {{ cr.in0 }} ;;
tile:
    SET LR10 CR0 ; SET LR8 CR0 ; SET LR9 LR7 ;;
    INC LR10 128 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR14 LR8 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.bstride }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
{% if k == 2 %}
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR7 1 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
{% else %}
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.bstride }} ; INC LR8 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
{% if k == 64 %}
{% for i in range(30) %}
    MULT.RC.VE LR14 LR8 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.bstride }} ; INC LR10 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.bstride }} ; INC LR8 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
{% endfor %}
{% else %}
    SET LR11 {{ cr.k }} ;;
    DEC LR11 4 ;;
more:
    MULT.RC.VE LR14 LR8 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.bstride }} ; DEC LR11 2 ; INC LR10 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.bstride }} ; INC LR8 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; BNE LR11 CR0 more ;;
{% endif %}
    MULT.RC.VE LR14 LR8 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.bstride }} ; INC LR10 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR7 1 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
{% endif %}
    ADD LR5 LR5 {{ cr.arow }} ; DEC LR4 1 ; BNE LR4 CR1 row ;;
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;

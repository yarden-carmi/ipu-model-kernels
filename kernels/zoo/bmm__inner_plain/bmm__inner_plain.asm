{# RHS stores batch on lanes; select a batch lane while reducing K. #}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR14 CR0 ; SET LR3 {{ cr.groups }} ;;
batch:
    SET LR4 CR0 ; SET LR13 CR0 ;;
row:
    SET LR9 LR13 ; SET LR10 CR0 ;;
column:
    SET LR5 LR12 ; SET LR6 LR10 ; SET LR11 {{ cr.achunks }} ;;
    SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    DEC LR7 1 ; INC LR8 127 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR14 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.tails }}.H ; INC LR7 1 ; ADD LR6 LR6 {{ cr.bstride }} ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
inner:
    MULT.RC.VE LR14 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.tails }}.H ; INC LR7 1 ; ADD LR6 LR6 {{ cr.bstride }} ; DEC LR8 1 ; BNE LR8 CR1 inner ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    DEC LR11 1 ; BEQ LR11 CR1 next_column ;;
    INC LR5 1 ; SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    DEC LR7 1 ; INC LR8 128 ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR0 ;;
    B inner ;;
next_column:
    INC LR10 1 ; INC LR9 1 ; BLT.S LR10 {{ cr.mend }} column ;;
    INC LR12 {{ (k + 127) // 128 }} ; INC LR4 1 ;;
{% if m == 1 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tails }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
    BEQ LR13 CR0 second_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR13 CR0 ; BLT.S LR4 {{ cr.mlast }} row ;;
{% endif %}
    INC LR14 1 ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
{% if m != 1 %}
second_row:
    INC LR13 64 ; B row ;;
{% endif %}

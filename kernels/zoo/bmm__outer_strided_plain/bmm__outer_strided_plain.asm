    {# The upstream layout puts M on lanes; gather K for each query. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ;;
row:
{% if k <= 128 %}
    SET LR6 LR1 ; SET LR7 {{ cr.k }} ; SET LR8 CR0 ;;
    DEC LR8 1 ; DEC LR7 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% if k > 1 %}
gather_fast:
    MULT.EE LR14 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 CR1.L ; INC LR8 1 ; ADD LR6 LR6 {{ cr.tiles }} ; DEC LR7 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; BNE LR7 CR1 gather_fast ;;
{% endif %}
    MULT.EE LR14 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 CR1.L ; INC LR8 1 ; SET LR3 CR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.H {{ cr.qf_in0 }}.L {{ cr.query }} LR3 ;;
{% else %}
    SET LR6 LR1 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR3 CR0 ;;
gather:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR14 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 CR1.L ; ADD LR6 LR6 {{ cr.tiles }} ; INC LR7 1 ;;
    INC LR8 1 ; BEQ LR7 {{ cr.k }} gather_last ;;
    BLT.S LR8 LR13 gather ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L {{ cr.query }} LR3 ; INC LR3 1 ; SET LR8 CR0 ; B gather ;;
gather_last:
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.H {{ cr.qf_in0 }}.L {{ cr.query }} LR3 ;;
{% endif %}
    SET LR3 CR0 ; SET LR4 LR11 ;;
{% if k <= 128 %}
    LD.MULT.CYCLIC LR0 {{ cr.query }} LR0 ;;
{% endif %}
{% if k <= 128 and n <= 128 %}
    SET LR5 CR0 ; SET LR3 LR9 ;;
    DEC LR5 1 ; DEC LR3 1 ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
{% if n > 1 %}
fast_column:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.dsfull }}.H ; INC LR5 1 ; INC LR4 1 ; DEC LR3 1 ; LD.MULT R0 LR4 {{ cr.in1 }} ; BNE LR3 CR1 fast_column ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.dsfull }}.H ; INC LR5 1 ;;
    B last_tile ;;
{% else %}
tile:
    SET LR5 CR0 ;;
column:
    SET LR6 CR0 ; SET LR7 LR4 ; SET LR8 CR0 ;;
{% if k > 128 %}
    LD.MULT.CYCLIC LR6 {{ cr.query }} LR0 ;;
{% endif %}
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    INC LR6 1 ; INC LR7 1 ; INC LR8 1 ;;
    BEQ LR8 {{ cr.arows }} last_first ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.dsfull }}.L ; LD.MULT.CYCLIC LR6 {{ cr.query }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    INC LR6 1 ; INC LR7 1 ; INC LR8 1 ;;
    BEQ LR8 {{ cr.arows }} last_more ;;
inner:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.dsfull }}.L ; LD.MULT.CYCLIC LR6 {{ cr.query }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    INC LR6 1 ; INC LR7 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.arows }} inner ;;
last_more:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.dsfull }}.H ; B dot_done ;;
last_first:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsfull }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.dsfull }}.H ;;
dot_done:
    ADD LR4 LR4 {{ cr.arows }} ; INC LR3 1 ; INC LR5 1 ;;
    BEQ LR3 LR9 last_tile ;;
    BLT.S LR5 LR13 column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B tile ;;
{% endif %}
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR10 1 ; INC LR14 1 ;;
    BLT.S LR14 LR13 same_atile ;;
    SET LR14 CR0 ; INC LR1 1 ;;
same_atile:
    INC LR12 1 ;;
    BEQ LR12 LR15 done ;;
    BLT.S LR10 {{ cr.m }} row ;;
    SET LR10 CR0 ; SET LR14 CR0 ; ADD LR11 LR11 {{ cr.rhs_batch }} ; B row ;;
done:
    HALT ;;

{% if m == 1 and k > 128 and (k + 127) // 128 <= 32 %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 {{ cr.groups }} ; SET LR9 CR0 ;;
unrolled_group:
    SET LR5 {{ cr.n }} ; SET LR6 LR3 ; SET LR7 LR2 ;;
unrolled_column:
    SET LR11 LR1 ; SET LR12 LR7 ;;
{% for i in range((k + 127) // 128) %}
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ; INC LR11 1 ;;
    INC LR12 1 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.widths }}.{{ 'H' if loop.last else 'L' }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR9 {{ cr.widths }}.{{ 'H' if loop.last else 'L' }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; ADD LR7 LR7 {{ cr.ktiles }} ; DEC LR5 1 ;;
    ADD LR6 LR6 LR15 ; BNE LR5 CR0 unrolled_column ;;
    ADD LR1 LR1 {{ cr.abatch }} ; ADD LR2 LR2 {{ cr.bbatch }} ; INC LR3 1 ;;
    DEC LR4 1 ; BNE LR4 CR1 unrolled_group ;;
    HALT ;;
{% endif %}
    BNE {{ cr.m }} CR1 general ;;
    BNE {{ cr.ktiles }} CR1 general ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.groups }} ;;
fast_group:
    SET LR5 {{ cr.n }} ; SET LR6 LR3 ; SET LR7 LR2 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
fast_column:
    BEQ LR5 CR1 fast_last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.widths }}.H ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; LD.MULT R0 LR7 {{ cr.in1 }} ; DEC LR5 1 ;;
    ADD LR6 LR6 LR15 ; B fast_column ;;
fast_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.widths }}.H ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    ADD LR1 LR1 {{ cr.abatch }} ; ADD LR2 LR2 {{ cr.bbatch }} ; INC LR3 1 ;;
    DEC LR4 1 ;;
    BNE LR4 CR0 fast_group ;;
    HALT ;;
general:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ;;
group:
    SET LR4 {{ cr.n }} ; SET LR5 LR1 ; SET LR6 LR2 ;;
column:
    SET LR6 LR2 ; SET LR7 {{ cr.m }} ; SET LR8 LR0 ;;
    SET LR9 CR0 ;;
row:
    SET LR10 {{ cr.ktiles }} ; SET LR11 LR8 ; SET LR12 LR5 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ; INC LR11 1 ;;
    INC LR12 1 ;;
    BEQ LR10 CR1 first_tail ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.widths }}.L ; DEC LR10 1 ;;
more:
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR14 ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ; INC LR11 1 ;;
    INC LR12 1 ;;
    BEQ LR10 CR1 tail ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.widths }}.L ; DEC LR10 1 ; B more ;;
first_tail:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.widths }}.H ; B next ;;
tail:
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.widths }}.H ;;
next:
    ADD LR8 LR8 {{ cr.ktiles }} ; INC LR9 1 ; DEC LR7 1 ;;
    BEQ LR7 CR0 last_store ;;
    INC LR13 128 ; BLT.S LR9 LR13 row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; SET LR9 CR0 ; DEC LR13 128 ; B row ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    ADD LR5 LR5 {{ cr.ktiles }} ; ADD LR2 LR2 LR15 ; DEC LR4 1 ; BNE LR4 CR1 column ;;
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ;;
    SET LR2 CR0 ; SET LR13 {{ cr.groups }} ;;
    SUB LR13 LR13 LR3 ;;
    INC LR13 1 ;;
group_offset:
    ADD LR2 LR2 {{ cr.mt }} ; DEC LR13 1 ; BNE LR13 CR1 group_offset ;;
    SET LR13 CR0 ; DEC LR3 1 ; BNE LR3 CR1 group ;;
    HALT ;;

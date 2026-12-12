{# Each RHS row is a transposed column; aggregate its dot product into
   the corresponding output lane. Accumulate successive K chunks. #}
{% macro columns(tag, ds, first) %}
{{ tag }}:
    SET LR10 CR0 ; SET LR11 LR8 ; SET LR12 LR9 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    DEC LR12 3 ; DEC LR10 1 ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ;;
    BEQ LR9 CR1 {{ tag }}_last ;;
{{ tag }}_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ ds }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR10 {{ cr.widths }}.{{ ds }} ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ; ADD LR11 LR11 {{ cr.chunks }} ; INC LR10 1 ; BLT.S LR10 LR12 {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ ds }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR10 {{ cr.widths }}.{{ ds }} ; INC LR10 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.groups }} ;;
group:
    SET LR5 {{ cr.m }} ;;
row:
    SET LR6 CR0 ; SET LR13 {{ cr.n }} ;;
tile:
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    BLT.S LR13 LR9 partial ;;
    B width_done ;;
partial:
    SET LR9 LR13 ;;
width_done:
    SET LR7 LR1 ; ADD LR8 LR2 LR6 ; SET LR14 {{ cr.chunks }} ;;
    BEQ LR14 CR1 first_tail ;;
    {{ columns('first_full', 'L', true) }}
    INC LR7 1 ; INC LR8 1 ; DEC LR14 1 ; B more_dispatch ;;
    {{ columns('first_tail', 'H', true) }}
    B store ;;
more_dispatch:
    BEQ LR14 CR1 more_tail ;;
    {{ columns('more_full', 'L', false) }}
    INC LR7 1 ; INC LR8 1 ; DEC LR14 1 ; B more_dispatch ;;
    {{ columns('more_tail', 'H', false) }}
store:
    BEQ LR13 LR9 last_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B stored ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
    INC LR3 1 ; ADD LR6 LR6 {{ cr.tilestep }} ;
    SUB LR13 LR13 LR9 ; BNE LR13 LR9 tile ;;
    ADD LR1 LR1 {{ cr.chunks }} ; DEC LR5 1 ; BNE LR5 CR1 row ;;
    ADD LR2 LR2 {{ cr.bbatch }} ; DEC LR4 1 ; BNE LR4 CR1 group ;;
    HALT ;;

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR12 CR0 ;;
group:
    SET LR4 CR0 ; ADD LR5 LR12 {{ cr.start }} ;;
head:
    SET LR6 CR0 ;;
row:
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    BGT.S {{ cr.n }} LR11 original_row ;;
    SET LR7 CR0 ; SET LR10 LR15 ;;
    BEQ LR10 CR1 opt_first_tail ;;
    B opt_first_full ;;
original_row:
    BEQ LR15 CR1 fast_row ;;
    SET LR7 CR0 ;;
tile:
    SET LR8 CR0 ;;
col:
    SET LR9 LR2 ; SET LR10 LR5 ; SET LR11 CR0 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    BEQ LR15 CR1 first_last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.outds }}.L ; INC LR9 1 ; INC LR10 1 ; INC LR11 1 ;;
    B more ;;
first_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ktail }}.H ; B next_col ;;
more:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    INC LR11 1 ;;
    BEQ LR11 LR15 more_last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.outds }}.L ; INC LR9 1 ; INC LR10 1 ; B more ;;
more_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.ktail }}.H ;;
next_col:
    ADD LR5 LR5 {{ cr.bstride }} ; INC LR8 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.n }} last_tile ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    BLT.S LR8 LR11 col ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
row_done:
    INC LR1 1 ; SUB LR5 LR5 {{ cr.headstep }} ; ADD LR2 LR2 {{ cr.astride }} ;;
    INC LR6 1 ;; 
    BLT.S LR6 LR13 row ;;
    ADD LR5 LR5 {{ cr.headstep }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.heads }} head ;;
    ADD LR12 LR12 LR14 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups }} group ;;
    HALT ;;
fast_row:
    SET LR7 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
fast_tile:
    SET LR8 CR0 ;;
fast_col:
    LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.ktail }}.H ; ADD LR5 LR5 {{ cr.bstride }} ; INC LR7 1 ;;
    INC LR8 1 ; BEQ LR7 {{ cr.n }} fast_last ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    BLT.S LR8 LR11 fast_col ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; B fast_tile ;;
fast_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B row_done ;;

{# Keep one query chunk resident while streaming the RHS columns. #}
{% macro opt_columns(tag, width, first, tail) %}
{{ tag }}:
    ADD LR9 LR5 LR7 ; ADD LR8 LR2 LR7 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; SET LR11 {{ cr.n }} ;;
    SET LR8 CR0 ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    DEC LR8 1 ; DEC LR11 2 ; BEQ {{ cr.n }} CR1 {{ tag }}_last ;;
{{ tag }}_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.{{ width }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR8 {{ cr.ktail }}.{{ width }} ; INC LR8 1 ; LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR9 LR9 {{ cr.bstride }} ; BLT.S LR8 LR11 {{ tag }}_loop ;;
{{ tag }}_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.{{ width }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR8 {{ cr.ktail }}.{{ width }} ; INC LR8 1 ; INC LR7 1 ; DEC LR10 1 ;;
    {% if tail %}B opt_store{% else %}BEQ LR10 CR1 opt_more_tail{% endif %} ;;
    {% if not tail %}B opt_more_full ;;{% endif %}
{% endmacro %}
    {{ opt_columns('opt_first_full', 'L', true, false) }}
    {{ opt_columns('opt_first_tail', 'H', true, true) }}
    {{ opt_columns('opt_more_full', 'L', false, false) }}
    {{ opt_columns('opt_more_tail', 'H', false, true) }}
opt_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR5 LR5 {{ cr.headstep }} ; B row_done ;;

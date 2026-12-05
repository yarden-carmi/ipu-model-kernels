{% macro mac(slot, scalar, first=false) -%}
    MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro rows(tag, ds) %}
{{ tag }}:
    {{ mac('LR11','LR2',true) }} SET LR10 LR6 ; SET LR13 LR2 ;;
    {{ mac('LR14','LR13') }} LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.heads }}.H ; INC LR13 1 ; SET LR12 {{ cr.cols }}.H ;;
{{ tag }}_reduce:
    {{ mac('LR0','LR13') }} LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.heads }}.H ; INC LR13 1 ; DEC LR12 1 ; BLT.S CR1 LR12 {{ tag }}_reduce ;;
    {{ mac('LR0','LR13') }} LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.heads }}.H ; INC LR13 1 ; BEQ LR8 CR1 {{ tag }}_last ;;
    {{ mac('LR0','LR15') }} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.{{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; ADD LR9 LR9 {{ cr.heads }}.H ; ADD LR7 LR7 {{ cr.rowsteps }}.L ; DEC LR8 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ; B {{ tag }} ;;
{{ tag }}_last:
    {{ mac('LR0','LR15') }} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.{{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; ADD LR9 LR9 {{ cr.heads }}.H ; B tile_done ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.heads }}.L ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR11 CR0 ; SET LR14 CR0 ;;
    INC LR11 128 ; INC LR14 128 ;;
    INC LR14 128 ;;
head:
    SET LR6 LR4 ; ADD LR15 LR2 {{ cr.dotds }}.H ;;
    DEC LR15 1 ;;
tile:
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR11 ; SET LR8 {{ cr.rows }}.L ; SET LR7 LR1 ; SUB LR9 LR5 {{ cr.heads }}.H ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; ADD LR6 LR6 {{ cr.heads }}.H ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ; ADD LR12 LR4 {{ cr.heads }}.H ;;
    ADD LR12 LR12 {{ cr.heads }}.H ;;
    DEC LR12 1 ;;
    BLT.S LR6 LR12 full_rows ;;
    B tail_rows ;;
    {{ rows('full_rows', 'L') }}
    {{ rows('tail_rows', 'H') }}
tile_done:
    INC LR5 1 ; SUB LR6 LR6 {{ cr.heads }}.H ;;
    INC LR6 1 ;;
    ADD LR12 LR4 {{ cr.heads }}.H ;;
    BLT.S LR6 LR12 tile ;;
    SET LR5 LR9 ; DEC LR3 1 ; BEQ LR3 CR1 done ;;
    INC LR5 1 ; ADD LR2 LR2 {{ cr.dotds }}.H ; ADD LR4 LR4 {{ cr.rows }}.H ;;
    BLT.S LR2 LR11 head ;;
    SET LR2 CR0 ; INC LR1 1 ; B head ;;
done:
    HALT ;;

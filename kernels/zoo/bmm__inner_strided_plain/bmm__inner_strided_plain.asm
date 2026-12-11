{# Each head is 64-aligned, so one reduction block never crosses a query row. #}
{% macro mac(first) -%}
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro load_key() -%}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;
{%- endmacro %}
{% macro output(half) %}
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.dot }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.dot }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.width }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
head:
    SET LR15 LR1 ; SET LR14 {{ cr.s0_m }} ;;
row:
    SET LR8 CR0 ;;
tile:
    ADD LR9 LR3 LR8 ; SET LR7 LR15 ; SET LR10 LR2 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR11 LR2 ; SET LR12 {{ cr.counts }}.H ;;
    {{ load_key() }} INC LR11 61 ;;
    {{ mac(true) }} {{ load_key() }} ADD LR9 LR9 {{ cr.tiles }} ;;
reduce:
    {{ mac(false) }} {{ load_key() }} ADD LR9 LR9 {{ cr.tiles }} ; INC LR10 1 ; BLT.S LR10 LR11 reduce ;;
    {{ mac(false) }} INC LR10 1 ; DEC LR12 64 ;;
    BEQ LR12 CR0 tile_done ;;
    INC.MODP2 LR10 CR1 7 ;;
    BNE LR10 CR0 next_block ;;
    INC LR7 1 ;;
next_block:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR11 LR10 ;;
    INC LR11 61 ; {{ load_key() }} ADD LR9 LR9 {{ cr.tiles }} ;;
    {{ mac(false) }} {{ load_key() }} ADD LR9 LR9 {{ cr.tiles }} ; B reduce ;;
tile_done:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.tiles }} full ;;
    {{ output('H') }}
    ADD LR15 LR15 {{ cr.arows }} ; DEC LR14 1 ; INC LR4 1 ; BNE LR14 CR1 row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.counts }}.L done ; ADD LR3 LR3 LR13 ; ADD LR2 LR2 {{ cr.counts }}.H ;;
normalize:
    BLT.S LR2 LR6 head ;;
    SUB LR2 LR2 LR6 ; INC LR1 1 ; B normalize ;;
full:
    {{ output('L') }}
    INC LR4 1 ; B tile ;;
done:
    HALT ;;

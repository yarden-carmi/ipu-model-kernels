{# One output row spans M. B supplies all K scalars from one packed row;
   A remains in its producer's layout and streams one vector per MAC. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro load_a() -%}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.strides }}.L
{%- endmacro %}
{% macro tile(tag, half) %}
{{ tag }}_tile:
    SUB LR9 LR5 {{ cr.strides }}.H ; SET LR13 {{ cr.sizes }}.H ; SUB LR6 LR6 {{ cr.tiles }} ;;
{{ tag }}_col:
    LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR9 LR9 {{ cr.strides }}.H ; SET LR8 LR4 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; SUB LR10 LR11 CR1 ;;
    {{ mac(true) }} ; {{ load_a() }} ; INC LR10 1 ;;
{{ tag }}_reduce:
    {{ mac() }} ; {{ load_a() }} ; INC LR10 1 ; BLT.S LR10 LR12 {{ tag }}_reduce ;;
    {{ mac() }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; ADD LR6 LR6 {{ cr.tiles }} ; INC LR10 1 ; DEC LR13 1 ; BNE LR13 CR1 {{ tag }}_col ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR15 {{ cr.groups }}.H ;;
    INC LR1 128 ;;
group:
    SET LR11 CR0 ; SET LR14 {{ cr.groups }}.L ;;
head:
    ADD LR12 LR11 {{ cr.sizes }}.L ; SET LR7 {{ cr.tiles }} ;;
    DEC LR12 3 ;;
select_tile:
    BEQ LR7 CR1 tail_tile ;;
    {{ tile('full', 'L') }}
    ADD LR6 LR6 {{ cr.rewind }} ; INC LR4 1 ; DEC LR7 1 ; B select_tile ;;
    {{ tile('tail', 'H') }}
    INC LR6 1 ; ADD LR8 LR8 {{ cr.strides }}.L ; ADD LR11 LR11 {{ cr.sizes }}.L ;;
    SUB LR4 LR8 {{ cr.tiles }} ; DEC LR14 1 ; BLT.S LR11 LR1 head_done ;;
    INC LR5 1 ; SET LR11 CR0 ;;
head_done:
    INC LR4 1 ; BNE LR14 CR0 head ;;
    ADD LR4 LR4 {{ cr.agap }} ; ADD LR5 LR5 {{ cr.bgap }} ; DEC LR15 1 ; BGT.S LR15 CR1 group ;;
    HALT ;;

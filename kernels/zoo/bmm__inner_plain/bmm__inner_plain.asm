{# Stream RHS columns, reducing each K chunk directly into output lanes. #}
{% macro chunk(tag, first, width) %}
{{ tag }}:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; SET LR8 LR3 ; SET LR7 CR0 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ; DEC LR7 1 ; INC LR10 1 ; BEQ LR6 CR1 {{ tag }}_last ;;
{{ tag }}_inner:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ width }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ width }} ; ADD LR8 LR8 {{ cr.chunks }} ; LD.MULT R0 LR8 {{ cr.in1 }} ; INC LR7 1 ; BLT.S LR7 LR12 {{ tag }}_inner ;;
{{ tag }}_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ width }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ width }} ; INC LR7 1 ; DEC LR9 1 ; BEQ LR9 CR1 store ;;
{% if k > 128 %}
    INC LR3 1 ; {% if k % 128 %}BEQ LR9 CR1 tail_chunk{% else %}B more_chunk{% endif %} ;;
{% if k % 128 %}    B more_chunk ;;{% endif %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR13 CR0 ; SET LR4 {{ cr.groups }} ;;
    DEC LR13 1 ;;
group:
    SET LR5 {{ cr.m }} ;;
row:
    SET LR6 {{ cr.n }} ; SET LR3 LR1 ;;
tile:
    SET LR10 LR2 ; SET LR9 {{ cr.chunks }} ; SET LR12 LR6 ;;
    BLE.S LR6 {{ cr.limit }} tile_width ;;
    SET LR12 {{ cr.limit }} ;;
tile_width:
    DEC LR12 3 ;;
    {{ chunk('first_chunk', true, 'H' if k <= 128 else 'L') }}
{% if k > 128 %}
    {{ chunk('more_chunk', false, 'L') }}
{% if k % 128 %}
    {{ chunk('tail_chunk', false, 'H') }}
{% endif %}
{% endif %}
store:
    BGT.S LR6 {{ cr.limit }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; ADD LR2 LR2 {{ cr.chunks }} ; DEC LR5 1 ; BNE LR5 CR1 row ;;
    ADD LR1 LR1 {{ cr.batchrows }} ; DEC LR4 1 ; BNE LR4 CR1 group ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; DEC LR6 128 ; ADD LR3 LR8 {{ cr.chunks }} ; B tile ;;

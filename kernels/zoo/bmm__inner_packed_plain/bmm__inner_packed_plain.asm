{# Keep the original group/head/query/tile traversal. With K contiguous
   on the RHS, stream columns instead of broadcasting K scalars. #}
{% macro dot(first, lanes) -%}
    MULT.RC.VV LR11 R0 0 LR14 {{ lanes }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ lanes }}
{%- endmacro %}
{% macro reduce(tag, first, lanes) %}
{{ tag }}:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR14 ; SET LR8 LR3 ; SET LR7 CR0 ;;
    LD.MULT R0 LR8 {{ cr.rhs_start }} ; DEC LR7 1 ; INC LR10 1 ; BEQ LR6 CR1 {{ tag }}_last ;;
{{ tag }}_inner:
    {{ dot(first, lanes) }} ; ADD LR8 LR8 {{ cr.stride }}.L ; LD.MULT R0 LR8 {{ cr.rhs_start }} ; INC LR7 1 ; BLT.S LR7 LR12 {{ tag }}_inner ;;
{{ tag }}_last:
    {{ dot(first, lanes) }} ; INC LR7 1 ; DEC LR9 1 ; BEQ LR9 CR1 store ;;
{% if k > 128 and k % 128 %}
    INC LR3 1 ; BEQ LR9 CR1 tail_chunk ;;
    B more_chunk ;;
{% elif k > 128 %}
    INC LR3 1 ; B more_chunk ;;
{% endif %}
{% endmacro %}
    SET LR14 CR0 ; SET LR1 CR0 ; SET LR0 CR0 ;;
    SET LR13 CR0 ;;
    DEC LR13 1 ;;
group:
    SET LR2 LR1 ; SET LR4 {{ cr.mh }}.H ;;
head:
    SET LR5 {{ cr.mh }}.L ; SET LR11 CR0 ;;
row:
    SET LR6 {{ cr.width }}.L ; SET LR3 LR2 ;;
tile:
    SET LR10 LR0 ; SET LR9 {{ cr.chunks }}.L ; SET LR12 LR6 ; BLE.S LR6 {{ cr.width }}.H tile_width ;;
    SET LR12 {{ cr.width }}.H ;;
tile_width:
    DEC LR12 3 ;;
    {{ reduce('first_chunk', true, cr.chunks ~ '.H' if k <= 128 else cr.ds ~ '.L') }}
{% if k > 128 %}
    {{ reduce('more_chunk', false, cr.ds ~ '.L') }}
{% if k % 128 %}
    {{ reduce('tail_chunk', false, cr.chunks ~ '.H') }}
{% endif %}
{% endif %}
store:
    BGT.S LR6 {{ cr.width }}.H full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; DEC LR5 1 ; BEQ LR5 CR1 finish_head ;;
    BNE LR11 {{ cr.pack_config }}.H next_slot ;;
    ADD LR0 LR0 {{ cr.stride }}.H ; SET LR11 CR0 ; B row ;;
next_slot:
    ADD LR11 LR11 {{ cr.pack_config }}.L ; B row ;;
finish_head:
    ADD LR0 LR0 {{ cr.stride }}.H ; ADD LR2 LR2 LR15 ; DEC LR4 1 ; BGT.S LR4 CR1 head ;;
    ADD LR1 LR1 {{ cr.group_rows }} ;;
    BNE LR1 {{ cr.all_group_rows }} group ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; DEC LR6 128 ;;
    ADD LR3 LR8 {{ cr.stride }}.L ; SUB LR3 LR3 {{ cr.chunks }}.L ; INC LR3 1 ; B tile ;;

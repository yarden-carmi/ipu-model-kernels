{% set pack = 128 // in0_d3 %}
{% set width = pack * in0_d3 %}
{% set tail_width = ((in0_d2 - 1) % pack + 1) * in0_d3 %}
{% set aligned = tail_width == width and k % width == 0 %}
{% set overlap = in1_d2 % 128 %}
{% set full = cr.ds_pair ~ '.L' %}
{% macro load_weight() -%}
LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1
{%- endmacro %}
{% macro mac(scalar='LR3', first=false) -%}
MULT.RC.VE LR0 {{scalar}} 0 LR0 {{full}} {{cr.qf_in0}}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; {{load_weight()}}
{%- endmacro %}
{% macro store(ds) -%}
ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR5
{%- endmacro %}
{% macro gather(count, label, end) %}
    {# Adjacent output channels are stride rows apart at a fixed token lane. #}
    SET LR2 LR7 ; SUB LR3 LR0 CR1 ; SET LR14 CR0 ; LD.MULT R0 LR7 {{cr.in1}} ;;
{% if count == 2 %}
    DEC LR14 1 ;;
{% elif count > 3 %}
    INC LR14 {{count - 3}} ;;
{% endif %}
{% if count > 1 %}
{{label}}:
    MULT.EE LR9 CR1 0 LR0 {{full}} {{cr.qf_in1}}.L ; AGG.SUM.FIRST LR3 {{cr.ds_pair}}.H ; INC LR3 1 ; ADD LR2 LR2 {{cr.stride}} ; LD.MULT R0 LR2 {{cr.in1}} ; BLT.S LR3 LR14 {{label}} ;;
{% endif %}
    MULT.EE LR9 CR1 0 LR0 {{full}} {{cr.qf_in1}}.L ; AGG.SUM.FIRST LR3 {{cr.ds_pair}}.H ; INC LR3 1 ; ADD LR7 LR2 {{cr.stride}} ; {{end}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR11 CR0 ; SET LR12 {{cr.groups_last}} ;;
    DEC LR5 1 ;;
batch:
    SET LR9 LR1 ; SET LR15 CR0 ; SET LR10 {{cr.tokens}} ;;
row:
    SET LR7 LR15 ; SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    DEC LR4 1 ;;
{% if in1_d2 >= 128 %}
    SET LR13 CR0 ;;
    INC LR13 {{in1_d2 // 128}} ;;
prefix_tile:
    {{gather(128, 'prefix_lane', store(full) ~ ' ; INC LR5 1')}}
    DEC LR13 1 ; BNE LR13 CR1 prefix_tile ;;
{% endif %}
    {{load_weight()}} ;;
tile:
    {# Restart at the same packed merge cursor for each output-channel tile. #}
    SET LR2 LR8 ; SET LR3 LR11 ;;
    {{mac('CR1', true)}} ; SET LR7 {{cr.k}} ; SET LR13 LR12 ;;
    {{mac('CR1')}}{% if aligned %} ; SET LR14 CR0{% endif %} ;;
{% if aligned %}
    INC LR14 {{width - 1}} ;;
aligned_chunk:
    SUB LR3 LR0 CR1 ; LD.MULT R0 LR2 {{cr.in0}} ;;
aligned_lane:
    {{mac()}} ; INC LR3 1 ;;
    {{mac()}} ; BLT.S LR3 LR14 aligned_lane ;;
    INC LR2 1 ; DEC LR7 {{width}} ;;
    BNE LR7 CR0 aligned_chunk ;;
    SET LR3 CR0 ;;
{% else %}
chunk:
    SET LR14 CR0 ; LD.MULT R0 LR2 {{cr.in0}} ;;
{% if tail_width != width %}
    BEQ LR13 CR0 short_group ;;
{% endif %}
    INC LR14 {{width}}{% if tail_width != width %} ; B size_chunk{% endif %} ;;
{% if tail_width != width %}
short_group:
    INC LR14 {{tail_width}} ;;
{% endif %}
size_chunk:
    SUB LR14 LR14 LR3 ;;
    BGE.S LR7 LR14 whole_chunk ;;
    ADD LR14 LR3 LR7 ; SET LR7 CR0 ; B dot_setup ;;
whole_chunk:
    SUB LR7 LR7 LR14 ; ADD LR14 LR14 LR3 ;;
dot_setup:
    DEC LR14 1 ; DEC LR3 1 ;;
lane:
    {{mac()}} ; INC LR3 1 ;;
    {{mac()}} ; BLT.S LR3 LR14 lane ;;
    INC LR3 1 ;;
    SET LR14 CR0 ;;
{% if tail_width != width %}
    BEQ LR13 CR0 last_group_width ;;
{% endif %}
    INC LR14 {{width}}{% if tail_width != width %} ; B advance_test{% endif %} ;;
{% if tail_width != width %}
last_group_width:
    INC LR14 {{tail_width}} ;;
{% endif %}
advance_test:
    BNE LR3 LR14 tile_done ;;
    INC LR2 1 ; SET LR3 CR0 ; DEC LR13 1 ; BNE LR13 CR0 next_chunk ;;
    SET LR13 {{cr.groups_last}} ;;
next_chunk:
    BNE LR7 CR0 chunk ;;
tile_done:
{% endif %}
{% if overlap %}
    BNE LR6 {{cr.tiles}} store_tile ;;
{% if n + overlap <= 128 %}
    SET LR8 LR2 ; SET LR11 LR3 ; SET LR12 LR13 ;;
{% endif %}
    SET LR7 LR15 ;;
{% if in1_d2 >= 128 %}
    SET LR14 CR0 ;;
    INC LR14 {{in1_d2 // 128}} ;;
overlap_base:
    ADD LR7 LR7 {{cr.stride}} ; DEC LR14 1 ; BNE LR14 CR1 overlap_base ;;
{% endif %}
    {{gather(overlap, 'overlap_lane', 'B store_tile')}}
store_tile:
{% endif %}
    BEQ LR6 CR1 last_tile ;;
    {{store(full)}} ; INC LR5 1 ; DEC LR6 1 ; B tile ;;
last_tile:
    {{store(cr.tail ~ '.L')}} ; INC LR5 1{% if not overlap or n + overlap > 128 %} ; SET LR8 LR2{% endif %} ;;
{% if not overlap or n + overlap > 128 %}
    SET LR11 LR3 ; SET LR12 LR13 ;;
{% endif %}
    SET LR14 CR0 ; INC LR9 {{in1_d0}} ;;
    INC LR14 {{(128 // in1_d0) * in1_d0}} ;;
    BLT.S LR9 LR14 next_row ;;
    SET LR9 LR1 ; INC LR15 1 ;;
next_row:
    DEC LR10 1 ; BNE LR10 CR1 row ;;
    SET LR14 CR0 ;;
    INC LR14 {{in1_d0 - 1}} ;;
    INC LR1 1 ; BLT.S LR1 LR14 batch ;;
    HALT ;;

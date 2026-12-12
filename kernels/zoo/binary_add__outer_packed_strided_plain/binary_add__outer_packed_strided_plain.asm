{# Gather the strided view into the accumulator in output-lane order,
   then add the corresponding contiguous row of in1. #}
{% set group_rows = (2 * in0_d1 + 127) // 128 %}
{% set plane_rows = group_rows * ((in0_d2 + 1) // 2) %}
{% set rem = (in0_d0 * in0_d1) % in0_d2 %}
{% set tail = out0_d2 % 128 %}
{% macro literal(reg, value) %}
{% if value < 256 %}
    SET {{ reg }} CR0 ;;
    {% if value %}INC {{ reg }} {{ value }} ;;{% endif %}
{% else %}
    {{ literal(reg, value // 256) }}
    {% for bit in range(8) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    {% endfor %}
    {% if value % 256 %}INC {{ reg }} {{ value % 256 }} ;;{% endif %}
{% endif %}
{% endmacro %}
{% macro advance(target) %}
{% if rem %}
    {{ literal('LR7', rem) }}
    ADD LR2 LR2 LR7 ; ADD LR3 LR3 {{ cr.source_stride }} ;;
    BLT.S LR2 {{ cr.source_depth }} {{ target }} ;;
    SUB LR2 LR2 {{ cr.source_depth }} ; INC LR3 1 ;;
{% else %}
    ADD LR3 LR3 {{ cr.source_stride }} ;;
{% endif %}
{% endmacro %}
{% macro finish_row(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
outer:
    SET LR8 LR10 ; SET LR9 LR11 ; SET LR12 CR0 ;;
plane:
    SET LR2 LR8 ; SET LR3 LR9 ; SET LR13 {{ cr.output_counts }}.H ;;
row:
    SET LR4 CR0 ;;
{% if tail %}
    {% if out0_d2 >= 128 %}
    SET LR15 CR0 ;;
    INC LR15 127 ; BNE LR13 CR0 locate ;;
    {% endif %}
    SET LR15 CR0 ;;
    {% if tail > 1 %}INC LR15 {{ tail - 1 }} ;;{% endif %}
{% else %}
    SET LR15 CR0 ;;
    INC LR15 127 ;;
{% endif %}
locate:
    SET LR5 LR3 ; SET LR6 CR0 ; SET LR7 LR2 ;;
{% if in0_d0 > 1 %}
    {{ literal('LR0', plane_rows) }}
source_plane:
    BLT.S LR5 {{ cr.source_width }} source_pair ;;
    SUB LR5 LR5 {{ cr.source_width }} ; ADD LR6 LR6 LR0 ; B source_plane ;;
source_pair:
{% endif %}
    {# An even group stride lets us multiply the even column directly. #}
{% if group_rows % 2 == 0 %}
    INC.MODP2 LR7 CR0 1 ;;
    SUB LR0 LR2 LR7 ;;
    SET LR7 CR0 ;;
    {% for bit in range(8, -1, -1) %}
        {% if 2 ** bit <= group_rows // 2 %}
        {% if 2 ** (bit + 1) <= group_rows // 2 %}
    ADD LR7 LR7 LR7 ;;
        {% endif %}
        {% if (group_rows // 2 // (2 ** bit)) % 2 %}
    ADD LR7 LR7 LR0 ;;
        {% endif %}
        {% endif %}
    {% endfor %}
    ADD LR6 LR6 LR7 ; SET LR7 LR2 ;;
    INC.MODP2 LR7 CR0 1 ;;
{% else %}
    {# Decode the column into its pair index and its slot. #}
{% for bit in range(13, 0, -1) %}
    {% if 2 ** bit < in0_d2 %}
    {{ literal('LR0', 2 ** bit) }}
    BLT.S LR7 LR0 pair_{{ bit }} ;;
    SUB LR7 LR7 LR0 ;;
    {{ literal('LR0', group_rows * 2 ** (bit - 1)) }}
    ADD LR6 LR6 LR0 ;;
pair_{{ bit }}:
    {% endif %}
{% endfor %}
{% endif %}
    BEQ LR7 CR0 source_lane ;;
    ADD LR5 LR5 {{ cr.source_width }} ;;
source_lane:
    SET LR0 CR0 ; SET LR7 CR0 ;;
    INC LR7 128 ;;
{% if group_rows <= 32 %}
    {# Strip the high row bits, then finish with a short unrolled tail. #}
    {% for step, half in [(16, 'H'), (8, 'L')] %}
    {% if group_rows > step %}
    BLT.S LR5 {{ cr.lane_cutoffs }}.{{ half }} lane_below_{{ step }} ;;
    SUB LR5 LR5 {{ cr.lane_cutoffs }}.{{ half }} ; INC LR6 {{ step }} ;;
lane_below_{{ step }}:
    {% endif %}
    {% endfor %}
    {% for step in range([group_rows - 1, 7] | min) %}
    BLT.S LR5 LR7 load_row ;;
    DEC LR5 128 ; INC LR6 1 ;;
    {% endfor %}
{% else %}
normalize:
    BLT.S LR5 LR7 load_row ;;
    DEC LR5 128 ; INC LR6 1 ; B normalize ;;
{% endif %}
load_row:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; BEQ LR4 LR15 add_row ;;
    INC LR4 1 ;;
    {{ advance('locate') }}
    B locate ;;
add_row:
    LD.MULT R0 LR1 {{ cr.in1 }} {% if tail and out0_d2 >= 128 %}; BEQ LR13 CR0 store_tail{% endif %} ;;
{% if out0_d2 >= 128 %}
    {{ finish_row('CR15.L') }}
    DEC LR13 1 ;;
{% if not tail %}
    BEQ LR13 CR0 next_plane ;;
{% endif %}
    B step_row ;;
{% endif %}
{% if tail %}
store_tail:
    {{ finish_row(cr.tail ~ '.L') }}
    B next_plane ;;
{% endif %}
step_row:
    {# Advance to the first source element of the next output row. #}
    {{ advance('row') }}
    B row ;;
next_plane:
    INC LR12 1 ;;
    BEQ LR12 {{ cr.source_width }} next_outer ;;
    INC LR8 {{ in0_d0 }} ;;
wrap_plane:
    BLT.S LR8 {{ cr.source_depth }} plane ;;
    SUB LR8 LR8 {{ cr.source_depth }} ; INC LR9 1 ; B wrap_plane ;;
next_outer:
    INC LR14 1 ;;
    BEQ LR14 {{ cr.output_counts }}.L done ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.source_depth }} outer ;;
    SET LR10 CR0 ; INC LR11 1 ; B outer ;;
done:
    HALT ;;

{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set panels = in0_d1 // 42 %}
{% set tail = in0_d1 % 42 %}
{% set edge_ds = cr.edge_ds ~ '.L' if in0_d2 in [16, 32, 64, 128] else none %}

{# Three vertical taps read the same input slot. The last tap of each
   nonfinal channel replaces that slot with the next channel's row. #}
{% macro taps(prefetch, tag) %}
    MULT.RC.VE LR9 LR7 0 LR11 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ;;
    MULT.RC.VE LR13 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1{% if not edge_ds %} ; LD.MULT.CYCLIC LR6 {{ cr.edge_tap }} LR15{% endif %} ;;
    {% if edge_ds %}MULT.RC.VE LR10 LR7 0 LR12 {{ edge_ds }} {{ qi }}{% else %}MULT.RC.VE LR15 LR7 0 LR0 {{ full }} {{ qi }}{% endif %} ; ACC.ADD ; INC LR7 1 ; ADD LR6 LR6 {{ cr.in0_d3 }}{% if prefetch %} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ; BLT.S LR7 LR8 mac_{{ tag }}{% endif %} ;;
{% endmacro %}

{% macro panel(count, tag) %}
    LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 CR0 ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR13 ; INC LR5 1 ; DEC LR7 1{% if count > 2 %} ; INC LR8 {{ count * 3 - 5 }}{% endif %} ;;
{% if count > 1 %}
mac_{{ tag }}:
    {{ taps(true, tag) }}
{% endif %}
    {{ taps(false, tag) }}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ; SET LR11 CR1 ; DEC LR12 1 ;;
    SET LR9 LR13 ; SET LR10 LR13 ;;
    DEC LR9 1 ; INC LR10 1 ;;
{% if not edge_ds %}
    {# For a height that is not a hardware partition width, mask just
       the positive vertical shift, once per input row. #}
    SET LR15 LR13 ; SET LR4 CR0 ; SET LR5 {{ cr.weight_rows }} ;;
    INC LR15 128 ; LD.MULT R0 LR5 {{ cr.weights }} ;;
prepare_edge:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR13 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.width }}.L {{ qi }} {{ cr.edge_tap }} LR4 ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.input_rows }} prepare_edge ;;
{% endif %}
tile:
    SET LR3 LR2 ; SET LR5 CR0 ;;
output_channel:
{% if bias %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR13 ;;
{% endif %}
    MULT.RC.VE LR13 {{ 'CR1' if bias else 'CR0' }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR4 LR2 ; SET LR1 LR2 ; INC LR5 1 ;;
    DEC LR4 1 ; INC LR1 2 ;;
x_tap:
    BLT.S LR4 CR0 skip_x ;;
    BGE.S LR4 {{ cr.in0_d3 }} skip_x ;;
    SET LR6 LR4 ;;
{% if panels <= 8 %}
{% for p in range(panels) %}
    {{ panel(42, 'full_' ~ p) }}
{% endfor %}
{% else %}
    SET LR14 CR0 ;;
    INC LR14 {{ panels }} ;;
full_panel:
    {{ panel(42, 'full') }}
    DEC LR14 1 ;;
    BLT.S CR0 LR14 full_panel ;;
{% endif %}
{% if tail %}
    {{ panel(tail, 'tail') }}
{% endif %}
next_x:
    INC LR4 1 ;;
    BLT.S LR4 LR1 x_tap ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR3 LR3 {{ cr.out0_d3 }} ; BLT.S LR5 {{ cr.weight_rows }} output_channel ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.out0_d3 }} tile ;;
    HALT ;;
skip_x:
    ADD LR5 LR5 {{ cr.rows_per_x }} ; B next_x ;;

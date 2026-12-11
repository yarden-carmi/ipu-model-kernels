{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro slot(id) %}
    SET LR9 {{ cr.chunks }} ;;
chunk_{{ id }}:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 CR0 ; BNE LR9 CR0 full_width_{{ id }} ;;
    SET LR7 {{ cr.last }} ;;
    DEC LR7 1 ;;
    B lane_{{ id }} ;;
full_width_{{ id }}:
    INC LR7 127 ;;
lane_{{ id }}:
    {{ load() }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load() }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load() }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load() }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; BLT.S LR3 LR7 lane_{{ id }} ;;
    BNE LR9 CR0 chunk_{{ id }} ;;
{% endmacro %}
{% macro group(valid, label) %}
    SET LR4 {% if valid < 4 %}{{ cr.partial_base }}{% else %}CR0{% endif %} ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile_{{ label }}:
    SET LR2 LR8 ; {{ load() }} ;;
    DEC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% for p in range(valid) %}
    {{ slot(label ~ '_' ~ p) }}
{% endfor %}
{% if valid < 4 %}
    ADD LR4 LR4 {{ cr.skip }} ;;
    BLT.S LR6 LR15 zero_{{ label }} ;;
    BEQ LR6 LR15 edge_{{ label }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B saved_{{ label }} ;;
edge_{{ label }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B saved_{{ label }} ;;
zero_{{ label }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
saved_{{ label }}:
    DEC LR6 1 ; BNE LR6 CR1 tile_{{ label }} ;;
    SET LR8 LR2 ;;
    INC LR8 1 ;;
{% else %}
    DEC LR6 1 ; BEQ LR6 CR1 last_{{ label }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile_{{ label }} ;;
last_{{ label }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ;;
    INC LR8 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR10 {{ cr.rows }} ;;
plane:
    SET LR11 {{ cr.width_last }} ;;
group:
{% if out0_d3 % 4 %}
    BEQ LR11 CR1 final_group ;;
{% endif %}
    {{ group(4, 'full') }}
    DEC LR11 1 ; BNE LR11 CR1 group ;;
    B next_plane ;;
{% if out0_d3 % 4 %}
final_group:
    {{ group(out0_d3 % 4, 'partial') }}
{% endif %}
next_plane:
    DEC LR10 1 ; BNE LR10 CR1 plane ;;
    HALT ;;

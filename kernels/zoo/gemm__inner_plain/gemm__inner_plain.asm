{% macro weight() -%}
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
{% macro mac(next=true, ctrl='') -%}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if next %} ; {{ weight() }}{% endif %}{{ ctrl }} ;;
{% endmacro %}
{% macro chunk() -%}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SUB LR3 LR0 CR1 ; INC LR2 1 ;;
{%- endmacro %}
{% macro store(ds, ctrl='') -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9{{ ctrl }} ;;
{%- endmacro %}
{% set rem = s0_k % 128 %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR5 CR0 ;;
    SET LR10 {{ cr.rows }} ; DEC LR8 1 ;;
row:
    SUB LR4 LR0 CR1 ; SET LR6 {{ cr.tiles }} ;;
tile:
    {{ weight() }} ; SET LR2 LR8 ; SET LR7 {{ cr.blocks }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ weight() }} ;;
{% if s0_k >= 128 %}
block:
    {{ chunk() }}
{% for group in range(4) %}
{% for lane in range(32) %}
    {{ mac(true, ' ; DEC LR7 1 ; BNE LR7 CR1 block' if group == 3 and lane == 31 else '') }}
{% endfor %}
{% endfor %}
{% endif %}
{% if rem %}
    {{ chunk() }}
{% if rem <= 32 %}
{% for lane in range(rem) %}
    {{ mac(lane + 1 < rem) }}
{% endfor %}
{% else %}
tail_lane:
    {{ mac(true, ' ; BLT.S LR3 ' ~ cr.end ~ ' tail_lane') }}
    {{ mac(false) }}
{% endif %}
{% endif %}
    LD.MULT R0 LR5 {{ cr.in1 }} ; SET LR9 LR5 ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR5 1 {% if not rem %}; DEC LR4 1 {% endif %}; BEQ LR6 CR0 last_tile ;;
    {{ store(cr.full, ' ; B tile') }}
last_tile:
    {{ store(cr.tail, ' ; ADD LR8 LR8 ' ~ cr.chunks ~ ' ; DEC LR10 1 ; BNE LR10 CR1 row') }}
    HALT ;;

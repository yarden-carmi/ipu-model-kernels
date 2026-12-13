{# Keep the packed GEMM's output-tile traversal and scalar/vector MAC.
   Each resident input row now supplies successive K lanes for the tile. #}
{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(lane, first=false) %}
MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro store(ds, more=false) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1{% if more %} ; DEC LR11 1 ; B tile{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR6 {{ cr.minusone }} ;;
    SET LR8 LR14 ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR11 {{ cr.tiles }} ;;
{% if k <= 128 %}
    {# Keep the entire activation row resident across all output tiles. #}
    LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1 ;;
{% endif %}
tile:
{% if k <= 128 %}
    SET LR3 {{ cr.minusone }} ; {{ load() }} ;;
{% else %}
    SET LR2 LR6 ; SET LR9 {{ cr.chunks }} ; {{ load() }} ;;
{% endif %}
    {{ mac('CR1', true) }} ; {{ load() }} ;;
{% if k > 128 %}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ; SET LR3 {{ cr.minusone }} ;;
{% if k % 128 != 0 %}
    SET LR7 {{ cr.fullend }} ; BNE LR9 CR0 lane ;;
{% if k % 128 == 1 %}
    B last_lane ;;
{% else %}
    SET LR7 {{ cr.end }} ;;
{% endif %}
{% endif %}
{% endif %}
{% if k > 1 %}
lane:
    {{ mac('LR3') }} ; INC LR3 1 ; {{ load() }} ; BLT.S LR3 {% if k <= 128 or k % 128 == 0 %}{{ cr.end }}{% else %}LR7{% endif %} lane ;;
{% endif %}
last_lane:
{% if k > 128 %}
    BEQ LR9 CR0 last_chunk ;;
    {{ mac('LR3') }} ; INC LR3 1 ; {{ load() }} ; B chunk ;;
{% endif %}
last_chunk:
    {{ mac('LR3') }} ; INC LR3 1 ; BEQ LR11 CR1 final_tile ;;
    {{ store(cr.full, true) }}
final_tile:
    {{ store(cr.tail) }}
row_end:
    {% if k > 128 %}SET LR6 LR2 ; {% endif %}DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;

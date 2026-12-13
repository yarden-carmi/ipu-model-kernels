{# Reuse each loaded weight row across up to eight input rows. #}
{% macro mac(prefetch, branch='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if prefetch %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }}{% endif %}{{ branch }} ;;
{% endmacro %}
{% macro chunk(count, end='') %}
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR3 {{ cr.minusone }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }} ;;
{% for lane in range(count - 1) %}
    {{ mac(true) }}
{% endfor %}
    {{ mac(false, end) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
    SET LR10 LR11 ;;
batch:
    SET LR6 LR15 ; SET LR4 {{ cr.minusone }} ;;
channel:
    SET LR7 {{ cr.tiles }} ; SET LR9 CR0 ;;
tile:
    ADD LR2 LR8 LR9 ; SET LR12 {{ cr.chunks }} ;;
    SUB LR2 LR2 {{ cr.tiles }} ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if k >= 8 %}
full_chunk:
    {{ chunk(8, ' ; DEC LR12 1 ; BNE LR12 CR1 full_chunk') }}
{% endif %}
{% if k % 8 %}
    {{ chunk(k % 8) }}
{% endif %}
    DEC LR7 1 ; BEQ LR7 CR1 tile_last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR9 1 ; SUB LR4 LR4 LR14 ; B tile ;;
tile_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
    ADD LR8 LR8 LR1 ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;

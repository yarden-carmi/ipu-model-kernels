{% macro mac(src, acc='ADD') -%}
MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.{{ acc }}
{%- endmacro %}
{% macro preload() -%}
LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; INC LR3 1
{%- endmacro %}
{% macro product_pair() %}
    {{ mac('LR6') }} ; {{ preload() }} ; INC LR6 1 ;;
    {{ mac('LR6') }} ; {{ preload() }} ;;
{% endmacro %}
{% macro finish(ds, tag, next_pixel) %}
    {{ mac('LR6') }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR4 LR4 {{ cr.tiles }}{% if next_pixel %} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; B pixel_{{ tag }}{% endif %} ;;
{% endmacro %}
{% macro outer_tile(ds, tag) %}
    SET LR2 CR0 ; SET LR4 LR10 ; SET LR5 {{ cr.pixels }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR3 LR1 CR1 ; SUB LR4 LR4 {{ cr.tiles }} ;;
{% if m > 1 %}
    LD.MULT.CYCLIC LR1 {{ cr.w }} LR8 ; ADD LR13 LR1 CR1 ;;
    INC LR13 1 ;;
{% else %}
    LD.MULT.CYCLIC LR1 {{ cr.w }} LR7 ;;
    LD.MULT.CYCLIC LR3 {{ cr.w }} LR8 ;;
{% endif %}
pixel_{{ tag }}:
{% if m > 1 %}
    MULT.RC.VE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR13 {{ cr.w }} LR0 ; SET LR3 LR13 ; SET LR6 LR12 ; DEC LR5 1 ;;
{% if k > 128 %}    SET LR9 {{ cr.pitch }} ;;{% endif %}
{% else %}
    MULT.RC.VE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR3 LR1 CR1 ; SET LR6 LR12 ; DEC LR5 1 ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ preload() }}{% if k > 128 %} ; SET LR9 {{ cr.pitch }}{% endif %} ;;
{% endif %}
{% if k > 128 %}
chunk_{{ tag }}:
    DEC LR9 1 ; BEQ LR9 CR1 {% if (k - 1) % 128 %}tail_mac_{{ tag }}{% else %}final_mac_{{ tag }}{% endif %} ;;
chunk_mac_{{ tag }}:
    {{ mac('LR6') }} ; {{ preload() }} ; INC LR6 1 ;;
    {{ mac('LR6') }} ; {{ preload() }} ; BLT.S LR6 LR11 chunk_mac_{{ tag }} ;;
    {{ mac('LR6') }} ; {{ preload() }} ; INC LR6 1 ;;
    {{ mac('LR6') }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    {{ preload() }} ; SET LR6 LR12 ; B chunk_{{ tag }} ;;
{% endif %}
{% set rem = (k - 1) % 128 %}
{% if k <= 32 %}
{% for j in range(rem) %}{{ product_pair() }}{% endfor %}
{% elif rem > 0 %}
tail_mac_{{ tag }}:
    {{ mac('LR6') }} ; {{ preload() }} ; INC LR6 1 ;;
    {{ mac('LR6') }} ; {{ preload() }} ; BLT.S LR6 {{ cr.rem }} tail_mac_{{ tag }} ;;
{% endif %}
final_mac_{{ tag }}:
    {{ mac('LR6') }} ; {{ preload() }} ; INC LR6 1 ; BEQ LR5 CR0 last_{{ tag }} ;;
    {{ finish(ds, tag, true) }}
last_{{ tag }}:
    {{ finish(ds, tag, false) }}
{% endmacro %}
{% macro run_tile(ds, tag, width) %}
{% if m == 1 and k > 128 %}
    SET LR2 CR0 ; SET LR9 {{ cr.pitch }} ; SET LR6 LR12 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR8 ; DEC LR9 1 ;;
    INC LR3 1 ; LD.MULT R0 LR3 {{ cr.w }} ;;
dot_first_{{ tag }}:
    {{ dot_pair('.FIRST', 'dot_first_' ~ tag, width) }}
dot_chunk_{{ tag }}:
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR8 ; SET LR6 LR12 ;;
    INC LR3 1 ; LD.MULT R0 LR3 {{ cr.w }} ;;
dot_more_{{ tag }}:
    {{ dot_pair('', 'dot_more_' ~ tag, width) }}
    DEC LR9 1 ; BNE LR9 CR1 dot_chunk_{{ tag }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.w }} LR0 ; ADD LR13 LR1 CR1 ;;
    {{ mac('CR1') }} ; LD.MULT.CYCLIC LR13 {{ cr.w }} LR0 ;;
    {{ mac('CR1') }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
{% else %}
    {{ outer_tile(ds, tag) }}
{% endif %}
{% endmacro %}
{% macro dot_pair(mode, label, width) %}
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ mode }} LR6 {{ cr.full }}.L ; INC LR6 1 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.w }} ; BEQ LR6 {{ width }} {{ label }}_last ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.w }} ; B {{ label }} ;;
{{ label }}_last:
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ;;
{% endmacro %}
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    INC LR7 128 ; INC LR8 128 ; INC LR11 126 ;;
    INC LR8 128 ; DEC LR12 1 ;;
{% if m == 1 and k > 128 %}
    SET LR3 {{ cr.dot_start }} ;;
{% endif %}
{% if n > 128 %}
full_tile:
    {{ run_tile(cr.full, 'full', 'LR11') }}
    ADD LR1 LR1 {{ cr.wrows }} ; INC LR10 1 ; BLT.S LR10 {{ cr.full_tiles }} full_tile ;;
{% endif %}
    {{ run_tile(cr.tail, 'tail', 'LR14') }}
    HALT ;;

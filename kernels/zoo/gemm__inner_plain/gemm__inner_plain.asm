{% set chunks = (k + 127) // 128 %}
{% if chunks <= 4 %}
{# Keep the channel's entire weight panel resident across all M tiles.
   Each product streams the next input row and reduces into the M lane. #}
{% set slots = ['LR0', 'LR1', 'LR2', 'LR3'] %}
{% set act = act_out0 | default('identity') %}
{% macro dot(prefetch, branch='', ds=none) %}
{% for j in range(chunks) %}
    MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if j == 0 %}.FIRST{% endif %} LR5 {{ cr.full }}.L{% if j == 0 %} ; INC LR5 1{% endif %}{% if not loop.last or prefetch %} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in0 }}{% endif %}{% if loop.last %}{{ branch }}{% if ds %} ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro tile(label, count, ds) %}
    SET LR5 CR0 ; SET LR10 CR0 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    DEC LR5 1 ; INC LR10 {{ count - 2 - (1 if chunks == 1 else 0) }} ;;
{% if count > 1 %}
{{ label }}:
    {{ dot(true, ' ; BLT.S LR5 LR10 ' ~ label) }}
{% endif %}
    {{ dot(false, ds=ds) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    INC LR1 128 ; DEC LR4 1 ; SET LR8 CR0 ;;
    ADD LR2 LR1 LR1 ; DEC LR8 1 ; SET LR9 CR0 ;;
    ADD LR3 LR2 LR1 ;;
resident_channel:
    SET LR7 CR0 ; SET LR6 {{ cr.tiles }} ;;
{% for slot in slots[:chunks] %}
    INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} {{ slot }}{% if loop.first %} ; DEC LR7 1{% endif %} ;;
{% endfor %}
{% if m > 128 %}
resident_tile:
    BEQ LR6 CR1 resident_tail ; DEC LR6 1 ;;
    {{ tile('resident_full_pixel', 128, cr.full) }}
    B resident_tile ;;
resident_tail:
{% endif %}
    {{ tile('resident_tail_pixel', (m - 1) % 128 + 1, cr.tail) }}
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.n }} resident_channel ;;
    HALT ;;
{% else %}
{# Dot products retain the handed K-lane input and accumulate directly into
   the M-lane output; each output channel has a contiguous weight panel. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR14 CR0 ; DEC LR0 1 ;;
channel:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR7 CR0 ;;
tile:
    INC LR0 1 ;;
    SET LR5 CR0 ; SET LR6 LR1 ;;
pixel:
    SET LR8 LR6 ; SET LR9 LR7 ; SET LR10 CR0 ;;
{% if (k + 127) // 128 <= 32 %}
    DEC LR8 1 ; DEC LR9 1 ;;
    LD.MULT R0 LR8 {{ cr.w }} ; INC LR8 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ; INC LR9 1 ;;
{% for i in range((k + 127) // 128) %}
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if i == 0 %}.FIRST{% endif %} LR5 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT R0 LR8 {{ cr.w }} ; INC LR8 1{% endif %} ;;
{% if not loop.last %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ; INC LR9 1 ;;
{% endif %}
{% endfor %}
{% else %}
chunk:
    LD.MULT R0 LR8 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.L ; INC LR8 1 ; INC LR9 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.chunks }} more_chunk ;;
    B pixel_done ;;
more_chunk:
    LD.MULT R0 LR8 {{ cr.w }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; INC LR8 1 ; INC LR9 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.chunks }} more_chunk ;;
{% endif %}
pixel_done:
    SET LR7 LR9 ; INC LR5 1 ; INC LR4 1 ;;
{% if (k + 127) // 128 <= 32 %}
    INC LR7 1 ;;
{% endif %}
    BEQ LR4 {{ cr.m }} store_tail ;;
    BLT.S LR5 {{ cr.limit }} pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; INC LR3 1 ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; ADD LR1 LR1 {{ cr.chunks }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.n }} channel ;;
    HALT ;;
{% endif %}

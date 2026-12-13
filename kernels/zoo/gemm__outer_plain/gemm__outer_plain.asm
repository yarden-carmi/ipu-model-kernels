{% set chunks = (k + 127) // 128 %}
{% if chunks == 1 %}
{# Keep both weight digits resident across the entire output channel.
   The cyclic slot holds the current pixel and is refilled on its second dot. #}
{% macro dot(ra) %}MULT.RC.VV LR0 {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L{% endmacro %}
{% macro tile(tag, count, ds, repeat=false) %}
{% if repeat %}{{ tag }}_tile:{% endif %}
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR11 CR0 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR10 1 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR11 1 ;;
{% if count > 1 %}
{{ tag }}_pixel:
    {{ dot('R0') }} ; INC LR11 1 ;;
    {{ dot('R1') }} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; INC LR10 1 ; BLT.S LR11 {{ 'LR6' if repeat else 'LR9' }} {{ tag }}_pixel ;;
{% endif %}
    {{ dot('R0') }} ; INC LR11 1 ;;
    {{ dot('R1') }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1{% if repeat %} ; DEC LR4 1 ; BNE LR4 CR1 {{ tag }}_tile{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; DEC LR8 1 ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR12 {{ cr.batches }} ;;
    INC LR1 128 ;;
    ADD LR2 LR1 LR1 ;;
batch_resident:
    SET LR7 CR0 ; SET LR13 {{ cr.n }} ;;
    DEC LR7 1 ;;
feature_resident:
    SET LR10 LR8 ; SET LR14 {{ cr.height }} ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR1 ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR2 ; INC LR7 1 ;;
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ;;
    LD.MULT R1 LR7 {{ cr.w }} ; INC LR7 1 ;;
row_resident:
{% if in0_d3 >= 128 %}
    SET LR4 LR3 ;;
    {{ tile('full', 128, cr.full, true) }}
{% endif %}
{% if in0_d3 % 128 %}
    {{ tile('tail', in0_d3 % 128, cr.tail) }}
{% endif %}
    DEC LR14 1 ; BNE LR14 CR1 row_resident ;;
    DEC LR13 1 ; BNE LR13 CR1 feature_resident ;;
    SET LR8 LR10 ; DEC LR12 1 ; BNE LR12 CR1 batch_resident ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR12 {{ cr.batches }} ;;
batch:
    SET LR9 CR0 ; SET LR13 {{ cr.n }} ;;
feature:
    SET LR10 LR8 ; SET LR14 {{ cr.height }} ;;
row:
{% for tile in range((in0_d3 + 127) // 128) %}
    SET LR11 CR0 ; SET LR15 {{ cr.tile_count if not loop.last else cr.tail_count }} ;;
pixel{{ tile }}:
    SET LR6 LR10 ; SET LR7 LR9 ; SET LR4 {{ cr.chunks }} {% if chunks == 1 %}; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endif %} ;;
    LD.MULT R0 LR7 {{ cr.w }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.one }}.L ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.one }}.L ; INC LR7 1 ; {% if chunks == 1 %}LD.MULT R0 LR7 {{ cr.w }}{% else %}LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endif %} ;;
chunk{{ tile }}:
{% if chunks != 1 %}
    LD.MULT R0 LR7 {{ cr.w }} ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.w }} ;;
{% if chunks == 1 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR7 1 ; DEC LR4 1 ; BNE LR4 CR1 chunk{{ tile }} ;;
{% endif %}
    ADD LR10 LR10 {{ cr.chunks }} ; INC LR11 1 ; DEC LR15 1 ; BNE LR15 CR1 pixel{{ tile }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.full if not loop.last else cr.tail) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endfor %}
    DEC LR14 1 ; BNE LR14 CR1 row ;;
    ADD LR9 LR9 LR1 ; DEC LR13 1 ; BNE LR13 CR1 feature ;;
    ADD LR8 LR8 LR2 ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
{% endif %}

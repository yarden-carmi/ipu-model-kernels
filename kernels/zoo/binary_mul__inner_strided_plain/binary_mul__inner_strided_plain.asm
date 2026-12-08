{% if out0_d0 == 4 and out0_d2 % 32 == 0 and columns % 8 == 0 %}
# Transpose blocks of eight columns and sixteen (pixel, batch) pairs.
# Scratch rows are column-major within the block. Multiply on the final
# gather, so the intermediate holds unscaled input values.
{% macro stage_pixel(g, last) %}
{% for b in range(4) %}
    MULT.VE LR14 CR1 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;
    LD.MULT R0 LR{{ 5 + (b + 1) % 4 }} {{ cr.in0 }} ;
    ADD LR{{ 5 + b }} LR{{ 5 + b }} {{ cr.chunks }} ;
    {% if g == 0 and b == 0 %}
    SET LR2 {{ cr.dstlo }} ; SET LR3 {{ cr.dsthi }} ;
    {% else %}ADDBI LRD2 1 ;{% endif %}
    {% if last and b == 3 %}
    INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L {{ cr.transpose }} LR9 ;
    BLT.S LR9 LR12 stage_row ;
    {% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR14 CR0 ; SET LR0 {{ cr.srclo }} ; SET LR1 {{ cr.srchi }} ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR9 1 ; SET LR4 CR0 ;;
block:
    # LR9 starts one row behind the next store. BLT.S sees it before INC.
    SET LR5 LR11 ; SET LR12 LR9 ;;
    INC LR12 {{ 8 * fullrows - 1 }} ;;
    ADD LR6 LR5 {{ cr.batchstride }} ;;
    ADD LR7 LR6 {{ cr.batchstride }} ;;
    ADD LR8 LR7 {{ cr.batchstride }} ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
stage_row:
{% for g in range(4) %}{{ stage_pixel(g, loop.last) }}{% endfor %}
    INC LR10 8 ; ADDBI LRD0 8 ; INC.MODP2 LR4 CR1 4 ;;
    BEQ LR4 CR0 stage_chunk ;;
    BLT.S LR10 LR15 block ;;
    BEQ LR14 CR0 gather_init ;;
stage_chunk:
    SET LR4 CR0 ; INC LR11 1 ; SET LR0 {{ cr.srclo }} ;;
    SET LR1 {{ cr.srchi }} ; BLT.S LR10 LR15 block ;;
gather_init:
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR6 LR15 ; SET LR15 CR0 ; SET LR7 CR0 ;;
    INC LR7 8 ; SET LR8 CR0 ;;
    INC LR8 {{ 7 * fullrows }} ;;
gather_block:
    # Walk the eight columns backwards so the byte-index lists can be
    # rebased in the first multiply without wrapping through negative bytes.
    SET LR0 {{ cr.srclo }} ; SET LR1 {{ cr.srchi }} ; SET LR10 CR0 ;;
    SET LR9 LR11 ; SET LR2 {{ cr.srclo }} ; SET LR3 {{ cr.srchi }} ;;
    LD.MULT R0 LR9 {{ cr.transpose }} ; ADDBI LRD0 120 ; ADDBI LRD2 120 ; ADD LR13 LR15 LR8 ;;
    ADDBI LRD0 16 ; ADD LR13 LR13 {{ cr.fullrows }} ;;
gather_column:
{% for i in range(16) %}
    MULT.VE LR14 {{ cr.scalar }} 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;
    {% if loop.first %}ADDBI LRD2 -120 ; ADDBI LRD0 -24 ; SUB LR13 LR13 {{ cr.fullrows }} ;
    {% else %}ADDBI LRD2 8 ; ADDBI LRD0 {{ 8 if i % 2 else -8 }} ;{% endif %}
    {% if i == 2 %}INC LR10 1 ;{% endif %}
    {% if i % 2 and not loop.last %}INC LR9 1 ; LD.MULT R0 LR9 {{ cr.transpose }} ;{% endif %}
    {% if loop.last %}
    SET LR9 LR11 ; LD.MULT R0 LR11 {{ cr.transpose }} ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;
    BLT.S LR10 LR7 gather_column ;
    {% endif %} ;;
{% endfor %}
    INC LR11 8 ; INC LR15 1 ; INC LR12 1 ;;
    SET LR13 LR15 ; BLT.S LR12 {{ cr.fullrows }} gather_block ;;
    DEC LR6 8 ; SET LR12 CR0 ; ADD LR15 LR15 LR8 ;;
    SET LR13 LR15 ; BNE LR6 CR0 gather_block ;;
    HALT ;;
{% else %}
# One input row per (batch, pixel). Its selected lane is the current
# flattened (head, column) modulo 128. Interleave batches in the output.
{% macro pixel(final, ds_half, first=false, repeat=false) %}
{% for b in range(out0_d0) %}
    MULT.VE LR14 {{ cr.scalar }} 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;
    {% if not final or not loop.last %}
    LD.MULT R0 LR{{ 5 + (b + 1) % out0_d0 }} {{ cr.in0 }} ;
    {% endif %}
    {% if not loop.first or not first %}ADDBI LRD2 1 ;{% endif %}
    ADD LR{{ 5 + b }} LR{{ 5 + b }} {{ cr.chunks }} ;
    {% if loop.last %}
        {% if final %}
    INC LR9 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ ds_half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;
        {% elif repeat %}
    DEC LR4 1 ; BNE LR4 CR1 {{ ds_half }}_pixels ;
        {% endif %}
    {% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro row(count, half) %}
    SET LR3 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {% if count > 2 %}
    SET LR4 CR0 ;;
    INC LR4 {{ count - 2 }} ;;
    {% endif %}
    {% if count > 1 %}{{ pixel(false, half, true) }}{% endif %}
    {% if count > 2 %}
{{ half }}_pixels:
    {{ pixel(false, half, false, true) }}
    {% endif %}
    {{ pixel(true, half, count == 1) }}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR9 1 ; SET LR14 CR0 ; SET LR13 CR0 ;;
column:
    SET LR5 LR11 ; SET LR12 CR0 ;;
{% for b in range(1, out0_d0) %}
    ADD LR{{ 5 + b }} LR{{ 4 + b }} {{ cr.batchstride }} ;;
{% endfor %}
{% if fullrows %}
full_row:
    {{ row(pixels, 'L') }}
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.fullrows }} full_row ;;
{% endif %}
{% if out0_d2 % pixels %}
    {{ row(out0_d2 % pixels, 'H') }}
{% endif %}
{% if out0_d0 == 4 and 0 < out0_d2 % 64 <= 32 %}
    MULT.VE LR14 CR0 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR9 1 ;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
{% endif %}
    INC LR10 1 ; INC.MODP2 LR13 CR1 7 ; ADDBI LRD0 1 ;;
    BEQ LR13 CR0 next_chunk ;;
    BLT.S LR10 LR15 column ;;
    HALT ;;
next_chunk:
    SET LR1 CR0 ; INC LR11 1 ; BLT.S LR10 LR15 column ;;
    HALT ;;
{% endif %}

{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ht = out0_d2 %}
{% set wt = out0_d3 %}
{% macro taps(slot, first) %}
    SET LR6 {{ slot }} ;;
    DEC LR6 1 ;;
    MULT.RC.VE LR6 CR1 0 LR9 {{ full }} {{ q }} ; ACC.MAX{{ '.FIRST' if first else '' }} ;;
    MULT.RC.VE LR6 CR1 0 LR8 {{ full }} {{ q }} ; ACC.MAX ; INC LR6 1 ;;
    MULT.RC.VE LR6 CR1 0 LR8 {{ full }} {{ q }} ; ACC.MAX ; INC LR6 1 ;;
{% endmacro %}
{% macro put_tile(start, count, tile) %}
    SET LR4 {{ cr.dst_lo }} ; SET LR5 {{ cr.dst_hi }} ; SET LR7 CR0 ;;
    {% if start %}INC LR7 {{ start }} ;;{% endif %}
    LD.MULT R0 LR7 {{ cr.pooled }} ;;
    {% for j in range(count) %}
    MULT.VE LR8 CR1 0 LR8 {{ full }} {{ q }} ; ACC.RESHAPE LRD2 LRD4 0 {% if not loop.first %}; ADDBI LRD4 1 {% endif %}{% if not loop.last %}; LD.MULT R0 LR7 {{ cr.pooled }} ; INC LR7 1 {% else %}; ACTIVATE.QUANTIZE identity {{ cr.outds ~ '.H' if count < 16 else full }} {{ q }} {{ cr.tiles }} LR1 {% endif %} ;;
    {% endfor %}
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR1 ; SET LR10 CR0 ;;
    INC LR10 128 ; DEC LR0 1 ;;
    ADD LR10 LR10 LR10 ;;
channel:
    SET LR2 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR5 128 ;;
pool_pair:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ; INC LR0 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ;;
    BEQ LR2 LR8 top ;;
    {{ taps('LR3', true) }}
    {{ taps('LR4', false) }}
    BEQ LR8 LR8 odd ;;
top:
    {{ taps('LR4', true) }}
odd:
    {{ taps('LR5', false) }}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ q }} {{ cr.pooled }} LR2 ; SET LR3 LR5 ; INC.MODP2 LR4 LR10 9 ; INC.MODP2 LR5 LR10 9 ;;
    INC LR2 1 ;;
    BGE.S {{ cr.limits }}.L LR2 pool_pair ;;

    SET LR11 CR0 ; SET LR14 CR0 ;;
x_group:
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; SET LR1 CR0 ;;
    ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;
    ADDB LRD2 LR11 ;;
    {% for y in range((ht + 15) // 16) %}
    {{ put_tile(y * 16, [16, ht - y * 16] | min, y) }}
    {% endfor %}

    SET LR15 CR0 ; SET LR7 CR0 ;;
    INC LR7 128 ;;
x_column:
    SET LR1 CR0 ;;
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; LD.MULT R0 LR1 {{ cr.tiles }} ;;
    SET LR4 LR2 ; SET LR5 LR3 ; ADDB LRD2 LR15 ;;
    {% for y in range((ht + 7) // 8) %}
    MULT.VE LR8 CR1 0 LR8 {{ full }} {{ q }} ; ACC.RESHAPE LRD2 LRD4 0 {% if y %}; ADDBI LRD2 {{ 8 if y % 2 else -8 }} ; ADDBI LRD4 8 {% endif %}{% if loop.last %}; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 {% elif y % 2 %}; LD.MULT R0 LR1 {{ cr.tiles }} ; INC LR1 1 {% endif %} ;;
    {% endfor %}
    INC LR12 1 ; INC LR14 1 ; INC LR15 16 ;;
    {% if wt < 64 %}BGE.S LR14 {{ cr.limits }}.H next_channel ;;{% endif %}
    BLT.S LR15 LR7 x_column ;;
    INC LR11 16 ;;
    BLT.S LR14 {{ cr.limits }}.H x_group ;;
next_channel:
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.rows }} channel ;;
    HALT ;;

{# Each butterfly exchanges the low lane bit with a channel row bit.
   Seven passes leave token bits on rows and channel bits on lanes. #}
{% macro exchange(bit) %}
{% set step = 2 ** bit %}
{% set src = 128 * (bit % 2) %}
{% set dst = 128 - src %}
    SET LR6 CR0 ;;
{% if bit < 6 %}
    SET LR5 CR14.L ;;
    {% set limit_adjust = 1 + (src if bit >= 2 else 0) - step %}
    {% if limit_adjust >= 0 %}INC LR5 {{ limit_adjust }}{% else %}DEC LR5 {{ -limit_adjust }}{% endif %} ;;
{% endif %}
{% if bit == 6 %}
    SET LR7 LR14 ;;
{% endif %}
group_{{ bit }}:
{% if bit >= 2 and bit < 6 %}
    SET LR1 LR6 ; SET LR4 LR6 ; SET LR0 LR6 ;;
    INC LR1 {{ src + step }} ; INC LR4 {{ dst }} ; INC LR0 {{ dst + step - 1 }} ;;
    INC LR6 {{ src }} ;;
{% endif %}
{% if bit >= 6 %}
    SET LR5 CR0 ; SET LR1 LR6 ; LD.MULT R0 LR6 {{ cr.tile }} ;;
    INC LR1 63 ;;
pair_{{ bit }}:
{% endif %}
{% for pair in range(1 if bit >= 6 else step) %}
{% if bit >= 2 and bit < 6 %}
    LD.MULT R0 LR6 {{ cr.tile }} ; INC LR0 1 ;;
{% elif bit == 6 %}
{% elif bit == 0 %}
    SET LR1 LR6 ; SET LR4 LR6 ; LD.MULT R0 LR6 {{ cr.tile }} ;;
{% else %}
    SET LR0 LR6 ; SET LR1 LR6 ; SET LR4 LR6 ;;
    INC LR0 {{ src }} ; INC LR1 {{ src + step }} ; INC LR4 {{ dst }} ; LD.MULT R0 LR0 {{ cr.tile }} ;;
{% endif %}
    MULT.VE LR15 CR1 0 LR15 CR15.L CR14.H ; ACC.STRIDE 16 on off LR15 ; LD.MULT R1 LR1 {{ cr.tile }} {% if bit == 0 %}; INC LR1 1 ; INC LR4 128{% elif bit == 6 %}; INC LR1 1{% endif %} ;;
    MULT.VE LR9 CR1 0 LR15 CR15.L CR14.H ; ACC.STRIDE 16 on off LR2 ; {% if bit == 6 %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7{% else %}ACTIVATE.QUANTIZE identity CR15.L CR14.H {{ cr.tile }} LR4{% endif %} {% if bit >= 2 and bit < 6 %}; INC LR1 1{% endif %} ;;
    MULT.VE LR15 CR1 0 LR15 CR15.L CR14.H ; ACC.STRIDE 16 on_inv off LR15 ; {% if bit == 6 %}ADD LR4 LR7 LR8{% elif bit >= 2 and bit < 6 %}INC LR4 1{% else %}INC LR4 {{ step }}{% endif %} ; INC LR6 1 {% if bit >= 6 %}; INC LR5 1{% endif %} ;;
    MULT.VE LR9 CR1 0 LR15 CR15.L CR14.H ; ACC.STRIDE 16 on_inv off LR2 ; {% if bit == 6 %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR7 LR7 {{ cr.chunks }} ; LD.MULT R0 LR6 {{ cr.tile }}{% elif bit >= 2 and bit < 6 %}ACTIVATE.QUANTIZE identity CR15.L CR14.H {{ cr.tile }} LR0{% else %}ACTIVATE.QUANTIZE identity CR15.L CR14.H {{ cr.tile }} LR4{% endif %} {% if bit >= 6 %}; BLT.S LR5 LR3 pair_{{ bit }}{% elif loop.last %}{% if bit >= 2 and src > step %}; DEC LR6 {{ src - step }}{% else %}; INC LR6 {{ step }}{% endif %} ; BLT.S LR6 LR5 group_{{ bit }}{% endif %} ;;
{% endfor %}
{% if bit < 6 %}
    INC LR3 {{ step }} ;;
{% else %}
    ADD LR7 LR7 LR8 ;;
    SUB LR7 LR7 {{ cr.chunks }} ;;
{% endif %}
{% endmacro %}

{% macro finish_sum(prefetch) %}
    MULT.VE LR15 CR1 0 LR15 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE identity CR15.L CR14.H {{ cr.tile }} LR7 {% if prefetch %}; ADD LR6 LR6 {{ cr.blocks }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; B sum_row{% endif %} ;;
{% endmacro %}

    INC LR9 128 ; INC LR2 2 ;;
tile:
    SET LR6 LR13 ; SET LR7 CR0 ; SET LR0 CR0 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; DEC LR7 1 ;;
sum_row:
    MULT.VE LR15 CR1 0 LR15 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.in1 }} ; INC LR0 1 ; BEQ LR0 CR14.L sum_tail ;;
    {{ finish_sum(true) }}
sum_tail:
    {{ finish_sum(false) }}
    SET LR3 CR0 ;;
    INC LR3 1 ;;
{% for bit in range(7) %}
    {{ exchange(bit) }}
{% endfor %}
    INC LR10 1 ; INC LR14 1 ; ADD LR13 LR13 {{ cr.chunkstep }} ;;
    BLT.S LR10 {{ cr.chunks }} tile ;;
    SET LR10 CR0 ; INC LR11 1 ; INC LR12 1 ;;
    SET LR14 LR7 ;;
    INC LR14 1 ;;
    BGE.S LR14 {{ cr.rows }} done ;;
    BLT.S LR11 {{ cr.blocks }} next_block ;;
    SET LR11 CR0 ; ADD LR12 LR12 {{ cr.batchjump }} ;;
next_block:
    SET LR13 LR12 ; B tile ;;
done:
    HALT ;;

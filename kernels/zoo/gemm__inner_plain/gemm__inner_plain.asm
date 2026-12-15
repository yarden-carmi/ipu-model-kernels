{# Walk pairs of spatial rows.  Each output word is assembled directly
   from one or two input words; the input channel stride is a whole padded
   spatial row group. #}
{% set width = in0_d3 %}
{% set ipitch = ((width + 255) // 256) * 2 %}
{% set phases = (2 * width + 127) // 128 %}
{% macro product(p) %}
{% set pos = p * 128 %}
{% set second = pos >= width %}
{% set mixed = pos < width and pos + 128 > width %}
{% set x = pos - (width if second else 0) %}
{% set shift = x % 128 %}
    SET LR1 LR5 ; SET LR4 LR8 ; LD.MULT R0 LR8 {{ cr.w }} ;;
{% if second %}    ADD LR1 LR1 {{ cr.ystep }} ;;
{% endif %}
{% if x // 128 %}    INC LR1 {{ x // 128 }} ;;
{% endif %}
    INC LR4 1 ; LD.MULT R1 LR4 {{ cr.w }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% for chunk in range((k + 127) // 128) %}
    INC LR4 1 ; SET LR2 CR0 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    INC LR4 1 ; LD.MULT R1 LR4 {{ cr.w }} ; SET LR12 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ; INC LR12 127 ;;
    INC LR9 {{ [127, k - chunk * 128] | min }} ;;
{% if k - chunk * 128 >= 128 %}    INC LR9 1 ;;
{% endif %}
{{ 'tap_' ~ p ~ '_' ~ chunk }}:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if mixed %}
    ADD LR15 LR1 {{ cr.ystep }} ;;
    DEC LR15 {{ x // 128 }} ; LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR10 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ; INC LR12 1 ;;
    MULT.RC.VE LR11 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR11 LR12 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR1 LR1 {{ cr.ipitch }} ; DEC LR9 1 ; BNE LR9 CR1 {{ 'tap_' ~ p ~ '_' ~ chunk }} ;;
{% elif shift %}
    SET LR15 LR1 ;;
    INC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR10 ;;
    MULT.RC.VE LR11 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ; INC LR12 1 ;;
    MULT.RC.VE LR11 LR12 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR1 LR1 {{ cr.ipitch }} ; DEC LR9 1 ; BNE LR9 CR1 {{ 'tap_' ~ p ~ '_' ~ chunk }} ;;
{% else %}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 1 ; INC LR12 1 ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR1 LR1 {{ cr.ipitch }} ; DEC LR9 1 ; BNE LR9 CR1 {{ 'tap_' ~ p ~ '_' ~ chunk }} ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    DEC LR3 1 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    INC LR10 127 ; INC LR11 64 ; SET LR14 {{ cr.batches }} ;;
    INC LR10 1 ;;
batch:
    SET LR6 {{ cr.features }} ; SET LR8 CR0 ;;
    INC LR8 1 ;;
feature:
    SET LR5 LR13 ; SET LR7 {{ cr.pairs }} ;;
pair:
{% for p in range(phases) %}
    {{ product(p) }}
{% endfor %}
    ADD LR5 LR5 {{ cr.ystep }} ;;
    ADD LR5 LR5 {{ cr.ystep }} ; DEC LR7 1 ; BNE LR7 CR1 pair ;;
    ADD LR8 LR8 {{ cr.wrows }} ; DEC LR6 1 ; BNE LR6 CR1 feature ;;
    ADD LR13 LR13 {{ cr.batchstep }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;

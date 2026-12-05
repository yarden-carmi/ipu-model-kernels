{% set chunks = (k + 127) // 128 %}
{% macro pass_feature(tag, offset) %}
    SET LR5 LR10 ; SET LR6 CR0 ; SET LR12 {{ cr.in0_d1 }} ;;
    INC LR6 {{ offset }} ; DEC LR5 1 ;;
    DEC LR6 1 ;;
{% for j in range(chunks) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR{{ j }} ; INC LR4 1 ;;
{% endfor %}
{{ tag }}:
{% for j in range(chunks) %}
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.RC.VV LR{{ j }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L{% if loop.first %} ; INC LR6 1{% endif %}{% if loop.last %} ; DEC LR12 1 ; BNE LR12 CR1 {{ tag }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro paired_positions() %}
    SET LR5 LR10 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    DEC LR5 1 ; DEC LR6 1 ; INC LR14 {{ out0_d1 - 1 }} ;;
    SET LR12 {{ cr.in0_d1 }} ;;
{% for j in range(2 * chunks) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR{{ j }} ; INC LR4 1 ;;
{% endfor %}
paired_loop:
{% for j in range(chunks) %}
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.RC.VV LR{{ j }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L{% if loop.first %} ; INC LR6 1{% endif %} ;;
    MULT.RC.VV LR{{ j + chunks }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR14 {{ cr.full }}.L{% if loop.first %} ; INC LR14 1{% endif %}{% if loop.last %} ; DEC LR12 1 ; BNE LR12 CR1 paired_loop{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    INC LR1 128 ;;
    ADD LR2 LR1 LR1 ;;
    ADD LR3 LR2 LR1 ;;
    SET LR7 CR0 ; SET LR8 {{ cr.in0_d0 }} ; SET LR10 CR0 ;;
    DEC LR7 1 ;;
batch:
    SET LR4 CR0 ; SET LR9 {{ cr.pairs }} ;;
    DEC LR4 1 ;;
pair:
    LD.MULT R1 LR4 {{ cr.w }} ; INC LR4 1 ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if chunks <= 2 %}
    {{ paired_positions() }}
{% else %}
    {{ pass_feature('first_positions', 0) }}
    {{ pass_feature('second_positions', out0_d1) }}
{% endif %}
{% if n % 2 %}
    BEQ LR9 CR1 last_pair ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.both }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 pair ;;
{% if n % 2 %}
    B batch_end ;;
last_pair:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.single }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
batch_end:
{% endif %}
    ADD LR10 LR10 {{ cr.batchstep }} ; DEC LR8 1 ; BNE LR8 CR1 batch ;;
    HALT ;;

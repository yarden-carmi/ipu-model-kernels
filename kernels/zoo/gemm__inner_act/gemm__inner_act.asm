{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1{% endmacro %}
{% macro tap(parts, branch='') %}
{% for d in range(parts) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load() }}{% if loop.last %} ; INC LR3 1{{ branch }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{# Each group ends with one two-digit tap. Chunks start on group boundaries. #}
{% macro digit_block(branch='') %}
{% for j in range(digit_group - 1) %}
    {{ tap(digits) }}
{% endfor %}
    {{ tap(digits - 1, branch) }}
{% endmacro %}
{% macro chunk(count, label) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ;;
{% if count == 128 %}
{% for block in range(128 // digit_group) %}
    {{ digit_block() }}
{% endfor %}
{% elif count >= digit_group %}
    SET LR7 CR0 ;;
{% set last = count // digit_group * digit_group - digit_group %}
{% for block in range((last + 30) // 31) %}
    INC LR7 {{ [31, last - block * 31] | min }} ;;
{% endfor %}
{{ label }}:
    {{ digit_block(' ; BLT.S LR3 LR7 ' ~ label) }}
{% endif %}
{% for j in range(count % digit_group) %}
    {{ tap(digits) }}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR10 CR0 ;;
row:
    SET LR15 CR0 ; SET LR9 CR0 ;;
tile:
{% if bias %}
    ADD LR4 LR15 {{ cr.bias_offset }} ;;
    {{ load() }} ;;
{% for d in range(digits) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; {{ 'ACC.ADD.FIRST' if loop.first else 'ACC.ADD' }}{% if not loop.last %} ; {{ load() }}{% endif %} ;;
{% endfor %}
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
    SET LR4 LR15 ; SET LR2 LR10 ;;
    DEC LR4 1 ; DEC LR2 1 ;;
    {{ load() }} ;;
{% if k // 128 > 1 %}
    SET LR6 {{ cr.full_chunks }} ;;
full_chunk:
{% endif %}
{% if k >= 128 %}
    {{ chunk(128, 'full_lanes') }}
{% endif %}
{% if k // 128 > 1 %}
    DEC LR6 1 ; BNE LR6 CR1 full_chunk ;;
{% endif %}
{% if k % 128 %}
    {{ chunk(k % 128, 'tail_lanes') }}
{% endif %}
    BEQ LR9 {{ cr.channel_last }} last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; ADD LR15 LR15 {{ cr.coeff_step }} ; INC LR9 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.normal_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR10 LR10 {{ cr.plane }} ; INC LR8 1 ; BLT.S LR8 {{ cr.groups }} row ;;
    HALT ;;

{% set chunks = (in0_d2 + 127) // 128 %}
{% set unroll_channels = in0_d1 <= 32 and in0_d1 * ([chunks, 33] | min) <= 128 %}
{% macro add_row(mask, step='') %}
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR14 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 {{ step }} ;;
{% endmacro %}
{% macro chunk(mask, label) %}
{% if unroll_channels %}
    LD.MULT R1 LR4 {{ cr.operand }} ; SET LR1 LR5 ;;
    {% for c in range(in0_d1) %}
        {{ add_row(mask, '; ADD LR1 LR1 ' ~ cr.chunk_count if not loop.last else '; INC LR4 1 ; INC LR5 1') }}
    {% endfor %}
{% else %}
    LD.MULT R1 LR4 {{ cr.operand }} ; SET LR1 LR5 ; SET LR3 CR0 ;;
{{ label }}_channel:
    {{ add_row(mask, '; ADD LR1 LR1 ' ~ cr.chunk_count ~ ' ; INC LR3 1 ; BLT.S LR3 ' ~ cr.channels_last ~ ' ' ~ label ~ '_channel') }}
    INC LR4 1 ; INC LR5 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR6 CR0 ; SET LR8 CR0 ; INC LR2 128 ;;
column:
    SET LR5 LR6 ; SET LR7 CR0 ;;
{% set full = (in0_d2 - 1) // 128 %}
{% if full <= 32 %}
    {% for i in range(full) %}
        {{ chunk('CR15.L', 'full_' ~ i) }}
    {% endfor %}
{% else %}
full_chunk:
    {{ chunk('CR15.L', 'full') }}
    INC LR7 1 ; BLT.S LR7 {{ cr.full_chunks_last }} full_chunk ;;
{% endif %}
    {{ chunk(cr.partial_tail ~ '.L', 'last') }}
    ADD LR6 LR6 {{ cr.full_rows }} ; INC LR8 1 ; BLT.S LR8 {{ cr.columns_last }} column ;;
    HALT ;;

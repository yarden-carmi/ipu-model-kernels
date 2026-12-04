{% macro row(mask) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR7 CR1 0 LR7 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 LR1 ;;
    MULT.VE LR8 CR1 0 LR7 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR1 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR7 CR0 ; INC LR8 128 ;;
outer:
    SET LR2 LR0 ; SET LR3 CR0 ;;
spatial:
{% set chunks = (out0_d2 + 127) // 128 %}
{% if chunks <= 32 %}
{% for c in range(chunks) %}
    {{ row(cr.tail ~ '.L' if c == chunks - 1 and out0_d2 % 128 else 'CR15.L') }}
{% endfor %}
{% else %}
    SET LR6 CR0 ;;
chunk:
    {{ row('CR15.L') }}
    INC LR6 1 ; BLT.S LR6 {{ cr.full_chunks }} chunk ;;
{% if out0_d2 % 128 %}
    {{ row(cr.tail ~ '.L') }}
{% endif %}
{% endif %}
    ADD LR2 LR2 {{ cr.jump }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.spatial_count }} spatial ;;
    ADD LR0 LR0 {{ cr.chunks }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.batch_count }} outer ;;
    HALT ;;

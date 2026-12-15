{# Keep each input's own QF and add directly in the accumulator. #}
{% macro add_row(mask, gathered=false) %}
{% if not gathered %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR2 LR4 ; INC LR1 1 ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}

{% macro gather_next(i) %}
{% set lane = 'LR3' if i % 2 == 0 else 'LR9' %}
{% set next = 'LR9' if i % 2 == 0 else 'LR3' %}
{% set up = out0_d1 % 128 > 64 %}
    MULT.EE {{ lane }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.one }}.L ; ADD LR2 LR2 {{ cr.step_rows }} ; ADD {{ next }} {{ lane }} {{ cr.step_lanes }} ; INC LR11 1 ; LD.MULT R0 LR2 {{ cr.in0 }} {% if out0_d1 % 128 %}; {{ 'BGE.S' if up else 'BLT.S' }} {{ lane }} LR12 ready_{{ i }}{% endif %} ;;
{% if out0_d1 % 128 %}
{% if up %}
    INC {{ next }} 128 ; DEC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% else %}
    DEC {{ next }} 128 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endif %}
ready_{{ i }}:
{% endif %}
{% endmacro %}

item:
    SET LR7 CR0 ; SET LR5 LR10 ;;
chunk:
{% if out0_d1 > 1 %}
    SET LR2 LR5 ; SET LR3 LR6 ; SET LR11 LR14 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% for group in range(4) %}
{% for k in range(31 if group == 3 else 32) %}
    {{ gather_next(group * 32 + k) }}
{% endfor %}
{% endfor %}
    MULT.EE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.one }}.L ; INC LR11 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    {{ add_row(cr.full ~ '.L', true) }}
    ADD LR5 LR5 LR15 ;;
{% else %}
{% if (out0_d2 + 127) // 128 <= 32 %}
{% for k in range((out0_d2 + 127) // 128) %}
    {{ add_row((cr.tail if loop.last else cr.full) ~ '.L') }}
{% endfor %}
{% elif out0_d2 % 128 %}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.blocks }} full_chunk ;;
    {{ add_row(cr.tail ~ '.L') }}
    BEQ LR0 CR0 item_done ;;
full_chunk:
    {{ add_row(cr.full ~ '.L') }}
    BEQ LR0 CR0 chunk ;;
{% else %}
    {{ add_row(cr.full ~ '.L') }}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.blocks }} chunk ;;
{% endif %}
{% endif %}
{% if out0_d1 > 1 %}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.blocks }} chunk ;;
{% endif %}
item_done:
    INC LR8 1 ; INC LR6 1 ;;
    BLT.S LR8 LR15 next_item ;;
{% if out0_d1 % 1024 != 0 %}
    SET LR7 {{ cr.pad_rows }} ;;
pad:
    SET LR2 LR4 ; INC LR4 1 ; DEC LR7 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BGT.S LR7 CR1 pad ;;
{% endif %}
    ADD LR10 LR10 LR13 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; BEQ LR0 CR0 check_end ;;
next_item:
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    BLT.S LR6 LR9 check_end ;;
    SET LR6 CR0 ; INC LR10 1 ;;
check_end:
    BLT.S LR1 {{ cr.input_rows }} item ;;
    HALT ;;

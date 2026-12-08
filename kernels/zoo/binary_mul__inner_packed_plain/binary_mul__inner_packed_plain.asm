{% macro block(b) %}
    LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
channels_{{ b }}:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR4 1 ; INC LR1 1 ;;
{% for k in range(chunks) %}
    MULT.RC.VE {{ 'LR2' if k % 2 else 'LR0' }} LR4 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.last_tail if k == chunks - 1 else cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 {% if k != chunks - 1 %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} {{ 'LR0' if k % 2 else 'LR2' }} ; INC LR1 1 {% else %}; BLT.S LR4 {{ cr.chan_tail if b == blocks - 1 else cr.full_count }} channels_{{ b }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR1 CR0 ; SET LR6 CR0 ;;
    DEC LR1 1 ;;
plane:
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% for b in range(blocks) %}
    {{ block(b) }}
{% endfor %}
    INC LR6 1 ; BLT.S LR6 {{ cr.planes }} plane ;;
    HALT ;;

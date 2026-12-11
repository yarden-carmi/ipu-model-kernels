    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ;;
    DEC LR3 1 ;;
{% set pack = [out0_d2, [1, 128 // out0_d3]|max]|min %}
{% set nrows = ((out0_d2 + pack - 1) // pack) * ((out0_d3 + 127) // 128) %}
{% macro packed_row(last) %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ 'H' if last else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1{% if not last %} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
{% endmacro %}
batch_loop:
    SET LR4 CR0 ; SET LR5 CR0 ;;
{% if out0_d1 <= 128 %}
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    {% if nrows <= 32 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% endif %}
{% endif %}
channel_loop:
{% if nrows <= 32 %}
    {% if out0_d1 > 128 %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR4 1 ;;
    {% endif %}
    {% if out0_d1 > 128 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% endif %}
    {% for i in range(nrows) %}
    {{ packed_row(loop.last) }}
    {% endfor %}
{% else %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR6 CR0 ; INC LR4 1 ;;
    BEQ {{ cr.channel_rows }} CR0 last_row ;;
row_loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.channel_rows }} row_loop ;;
last_row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ;;
{% endif %}
{% if out0_d1 <= 128 %}
    {% if nrows <= 32 %}
    INC LR5 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR5 {{ cr.channels_last }} channel_loop ;;
    {% else %}
    INC LR5 1 ; BLT.S LR4 {{ cr.channels }} channel_loop ;;
    {% endif %}
    INC LR2 1 ;;
{% else %}
    INC LR5 1 ;;
    INC.MODP2 LR5 CR0 7 ;;
    BNE LR5 CR0 no_next_chunk ;;
    INC LR2 1 ;;
no_next_chunk:
    BLT.S LR4 {{ cr.channels }} channel_loop ;;
    BEQ LR5 CR0 batch_aligned ;;
    INC LR2 1 ;;
batch_aligned:
{% endif %}
    INC LR7 1 ; BLT.S LR7 {{ cr.batch }} batch_loop ;;
    HALT ;;

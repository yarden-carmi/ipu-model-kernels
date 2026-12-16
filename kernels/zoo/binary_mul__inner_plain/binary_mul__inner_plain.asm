{% macro chunk(ds, branch='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 {% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR3 CR0 ;;
row:
{% set chunks = (in0_d3 + 127) // 128 %}
{% if chunks <= 32 %}
{% for i in range(chunks) %}
    {% if loop.last %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.group_last }} row ;;
    {% else %}
    {{ chunk(cr.ds_pair ~ '.H') }}
    {% endif %}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
chunk_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 LR8 chunk_loop ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.group_last }} row ;;
{% endif %}
    HALT ;;

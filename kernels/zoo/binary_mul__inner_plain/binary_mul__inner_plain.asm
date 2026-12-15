{% if in0_d3 == 3 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR7 {{ cr.src_indices }} ; SET LR8 CR0 ;;
    SET LR9 {{ cr.dst_indices }} ; DEC LR1 1 ;;
pair:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    LD.MULT R0 LR0 {{ cr.scale }} ;;
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD6 5 ; INC LR0 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    LD.MULT R0 LR0 {{ cr.scale }} ;;
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 5 ; INC LR0 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pack_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pack_ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; BLT.S LR0 {{ cr.last_row }} pair ;;
    HALT ;;
{% elif broadcast == 'none' and in0_d3 == 80 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
loop_none:
    SET LR6 {{ cr.src_indices }} ; SET LR7 {{ cr.dst_indices }} ; SET LR8 {{ cr.src_indices }} ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    SET LR9 {{ cr.dst_indices }} ; LD.MULT R0 LR0 {{ cr.scale }} ;;
{% for i in range(10) %}
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 {% if i > 0 %}; ADDBI LRD6 8 ; ADDBI LRD8 8 {% endif %};;
{% endfor %}
    SET LR6 {{ cr.src_indices }} ; SET LR7 {{ cr.dst_indices }} ; INC LR0 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
    ADDBI LRD8 8 ; LD.MULT R0 LR0 {{ cr.scale }} ;;
{% for i in range(6) %}
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 {% if i > 0 %}; ADDBI LRD6 8 ; ADDBI LRD8 8 {% endif %};;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR8 {{ cr.src_indices }} ; SET LR9 {{ cr.dst_indices }} ;;
    ADDBI LRD6 8 ;;
{% for i in range(4) %}
    MULT.RC.VV LR2 R0 0 LR2 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 {% if i > 0 %}; ADDBI LRD6 8 ; ADDBI LRD8 8 {% endif %};;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pack_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR0 1 ; BLT.S LR0 {{ cr.last_row }} loop_none ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT R0 LR0 {{ cr.scale }} ;;
{% if in0_d3 <= 128 %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    BEQ {{ cr.last_row }} CR0 final ;;
    DEC LR1 1 ;;
stream:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BLT.S LR4 {{ cr.penultimate }} stream ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
final:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
{% else %}
    SET LR4 CR0 ; DEC LR1 1 ;;
group:
    SET LR3 CR1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; BEQ {{ cr.chunks }} CR1 tail ;;
chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.chunk_last }} chunk ;;
tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR4 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.group_last }} group ;;
    HALT ;;
{% endif %}
{% endif %}

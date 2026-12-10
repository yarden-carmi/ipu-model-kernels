    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
row:
    {% if in0_d2 == 240 and in0_d1 % 16 == 0 %}
    SET LR3 CR0 ; SET LR4 CR0 ;;
    {% macro segment(srcrow, src, dst, count, label) %}
    SET LR1 LR3 ; SET LR6 {{ cr.indices_lo }} ; SET LR7 {{ cr.indices_hi }} ;;
    {% if srcrow %}INC LR1 {{ srcrow }} ;;{% endif %}
    SET LR8 {{ cr.indices_lo }} ; SET LR9 {{ cr.indices_hi }} ; SET LR12 CR0 ;;
    {% if src %}ADDBI LRD6 {{ src }} ;;{% endif %}
    {% if dst %}ADDBI LRD8 {{ dst }} ;;{% endif %}
    {% if count <= 32 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% for step in range(count // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 {% if step %}; ADDBI LRD6 8 ; ADDBI LRD8 8{% endif %} ;;
    {% endfor %}
    {% else %}
    SET LR13 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR13 {{ count // 8 }} ;;
seg_{{ label }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 0 ;;
    ADDBI LRD6 8 ; ADDBI LRD8 8 ; INC LR12 1 ;;
    BLT.S LR12 LR13 seg_{{ label }} ;;
    {% endif %}
    {% endmacro %}
group8:
    {% for r in range(15) %}
    {% set p = r * 128 %}
    {% set item = p // 240 %}
    {% set offset = p % 240 %}
    {% set first = [128, 240 - offset, 128 - offset % 128] | min %}
    {{ segment(item * 2 + offset // 128, offset % 128, 0, first, r ~ '_a') }}
    {% if first < 128 %}
    {% set p2 = p + first %}
    {% set item2 = p2 // 240 %}
    {% set off2 = p2 % 240 %}
    {{ segment(item2 * 2 + off2 // 128, off2 % 128, first, 128 - first, r ~ '_b') }}
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endfor %}
    INC LR3 16 ; INC LR4 1 ;;
    BLT.S LR4 LR15 group8 ;;
    {% elif in0_d2 % 128 == 0 %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
batch:
    SET LR4 CR0 ;;
copy_batch:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.batch_input_rows }} copy_batch ;;
    {% if in0_d1 % 16 %}
    SET LR4 CR0 ;;
padding:
    MULT.RC.VE LR0 CR0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.batch_padding_rows }} padding ;;
    {% endif %}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.batches_limit }} batch ;;
    {% else %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    BLT.S LR3 {{ cr.channel_chunks }} full_row ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ; SET LR3 CR0 ; B next_row ;;
full_row:
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; INC LR2 1 ;;
next_row:
    BLT.S LR1 {{ cr.outrows }} row ;;
    {% endif %}
    HALT ;;

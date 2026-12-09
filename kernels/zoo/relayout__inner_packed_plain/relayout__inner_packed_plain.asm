{% if in0_d2 <= 128 and in0_d3 * 4 <= 128 and (in0_d3 * 4) % 16 == 0 and (in0_d2 + 3) // 4 <= 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR3 128 ; DEC LR1 1 ;;
packed_plane:
    {% for i in range((in0_d2 + 3) // 4) %}
    SET LR2 LR5 ;;
    {% if (i * 4 * in0_d3) // 128 %}INC LR2 {{ (i * 4 * in0_d3) // 128 }} ;;{% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR3 ;;
    SET LR4 CR0 ;;
    {% if (i * 4 * in0_d3) % 128 %}INC LR4 {{ (i * 4 * in0_d3) % 128 }} ;;{% endif %}
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.final_tail4 if loop.last else cr.group_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
    INC LR5 {{ in0_d3 + 1 }} ; INC LR6 1 ; BLT.S LR6 {{ cr.plane_count }} packed_plane ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ;;
plane:
    SET LR4 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
rows:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.output_tail if in0_d2 * in0_d3 <= 128 else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR4 {{ cr.data_rows }} rows ;;
    ADD LR2 LR2 {{ cr.input_skip }} ; INC LR3 1 ; BLT.S LR3 {{ cr.plane_count }} plane ;;
    HALT ;;
{% endif %}

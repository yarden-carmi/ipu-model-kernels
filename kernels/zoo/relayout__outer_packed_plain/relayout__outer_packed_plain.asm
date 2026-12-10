    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ;;
plane:
    {% set cuts = namespace(v=[0]) %}
    {% for h in range(1, in0_d2) %}
      {% if h % 128 == 0 or (h + in0_d2) % 128 == 0 %}
        {% set cuts.v = cuts.v + [h] %}
      {% endif %}
    {% endfor %}
    {% set cuts.v = cuts.v + [in0_d2] %}
    {% for seg in range(cuts.v|length - 1) %}
    {% set start = cuts.v[seg] %}
    {% set end = cuts.v[seg+1] %}
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    {% if start % 128 %}INC LR10 {{ start % 128 }} ;;{% endif %}
    {% if (start + in0_d2) % 128 %}INC LR11 {{ (start + in0_d2) % 128 }} ;;{% endif %}
    {% if end-start > 1 %}
    SET LR13 CR0 ;;
    INC LR13 {{ end-start }} ;;
    {% endif %}
height_{{ seg }}:
    SET LR3 LR2 ; SET LR15 LR2 ; SET LR9 CR0 ;;
    {% if start // 128 %}INC LR3 {{ start // 128 }} ;;{% endif %}
    {% if (start + in0_d2) // 128 %}INC LR15 {{ (start + in0_d2) // 128 }} ;;{% endif %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    {% if in0_d3 // 2 %}
width_{{ seg }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR10 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.transpose_group }} ;;
    LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR0 ; SET LR4 CR0 ; SET LR5 CR0 ; ADDBI LRD6 1 ;;
    ADDB LRD4 LR11 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR15 LR15 {{ cr.transpose_group }} ; INC LR9 1 ;;
    ADDBI LRD6 1 ; BLT.S LR9 {{ cr.transpose_pairs }} width_{{ seg }} ;;
    {% endif %}
    {% if in0_d3 % 2 %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR10 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR8 1 ; INC LR10 1 ;;
    INC LR11 1 ;;
    {% if end-start > 1 %}
    BLT.S LR8 LR13 height_{{ seg }} ;;
    {% endif %}
    {% endfor %}
    ADD LR2 LR2 {{ cr.transpose_plane }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.plane_total }} plane ;;
    HALT ;;

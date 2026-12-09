// Walk the last dimension, gathering each group of rows into output lanes.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
column:
    SET LR6 CR0 ; SET LR7 LR3 ;;
group:
    SET LR8 CR0 ; SET LR9 LR7 ;;
    SET LR10 CR0 ;;
    INC LR10 64 ;;
    {% if out0_d1 % 64 %}
    BLT.S LR6 {{ cr.lastgroup }} full_group ;;
    SET LR10 CR0 ;;
    INC LR10 {{ out0_d1 % 64 }} ;;
full_group:
    SET LR8 CR0 ;;
    {% endif %}
gather:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.scalar }}.L ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR8 {{ cr.scalar }}.L ; ADD LR9 LR9 {{ cr.width }} ;;
    INC LR8 1 ;;
    BLT.S LR8 LR10 gather ;;
    {% if out0_d1 % 64 %}
    BLT.S LR6 {{ cr.lastgroup }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B stored ;;
store_full:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    {% if out0_d1 % 64 %}
stored:
    {% endif %}
    INC LR1 1 ; INC LR6 1 ;;
    {% for x in range(0, (64 * ((in0_d2 + 127) // 128)) // 255) %}INC LR7 255 ;;{% endfor %}
    {% if (64 * ((in0_d2 + 127) // 128)) % 255 %}INC LR7 {{ (64 * ((in0_d2 + 127) // 128)) % 255 }} ;;{% endif %}
    BLT.S LR6 {{ cr.groups }} group ;;
    INC LR4 1 ; INC LR5 1 ;;
    {% if in0_d2 > 128 %}
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    BLT.S LR4 LR11 no_wrap ;;
    SET LR4 CR0 ; INC LR3 1 ;;
no_wrap:
    {% endif %}
    BLT.S LR5 {{ cr.columns }} column ;;
    HALT ;;

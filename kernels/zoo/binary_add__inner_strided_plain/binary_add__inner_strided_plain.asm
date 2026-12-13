{% if out0_d3 <= 128 %}
{% macro fast(next) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if next %}; INC LR1 1 ; ADD LR5 LR5 {{ cr.channels }} ; INC LR8 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR8 {{ cr.limit }} fast_loop{% else %}; INC LR1 1{% endif %} ;;
{% endmacro %}
fast_channel:
    SET LR5 LR6 ; SET LR8 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
{% if in0_d2 > 1 %}
fast_loop:
    {{ fast(true) }}
{% endif %}
    {{ fast(false) }}
    INC LR6 1 ;;
{% if in0_d0 > 1 %}
    ADD LR11 LR9 {{ cr.channels }} ;;
    BNE LR6 LR11 fast_continue ;;
    ADD LR9 LR9 {{ cr.batch }} ;;
    SET LR6 LR9 ;;
fast_continue:
{% endif %}
    BLT.S LR1 {{ cr.rows }} fast_channel ;;
    HALT ;;
{% else %}
{% macro add_row(mask) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
channel:
    SET LR5 LR6 ; SET LR7 {{ cr.plane }} ;;
row:
    SET LR3 {{ cr.blocks }} ;;
chunk:
    LD.MULT R0 LR5 {{ cr.in0 }} ; DEC LR3 1 ;;
    BEQ LR3 CR0 tail ;;
    {{ add_row(cr.full ~ '.L') }}
    INC LR5 1 ; DEC LR7 1 ; BEQ LR0 CR0 chunk ;;
tail:
    {{ add_row(cr.mask ~ '.L') }}
    ADD LR5 LR5 {{ cr.rowstep }} ; DEC LR7 1 ;;
    BNE LR7 CR0 row ;;
    ADD LR6 LR6 {{ cr.blocks }} ;
{% if in0_d0 > 1 %}
    ADD LR11 LR9 {{ cr.channels }} ;;
    BNE LR6 LR11 continue_channel ;;
    ADD LR9 LR9 {{ cr.batch }} ;;
    SET LR6 LR9 ;;
continue_channel:
{% else %}
    NOP ;;
{% endif %}
    BLT.S LR1 {{ cr.rows }} channel ;;
    HALT ;;
{% endif %}

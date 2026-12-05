{% macro normalize(label) %}
    BNE LR6 LR15 norm_done_{{ label }} ;;
    INC LR10 1 ; SET LR6 CR0 ; SET LR4 {{ cr.src0 }} ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    SET LR5 {{ cr.src1 }} ;;
    {% if in0_d2 > 128 and in0_d2 < 256 %}
    BNE LR15 LR14 norm_first_{{ label }} ;;
    SET LR15 CR0 ;;
    INC LR15 {{ in0_d2 - 128 }} ; B norm_done_{{ label }} ;;
norm_first_{{ label }}:
    SET LR15 LR14 ;;
    {% endif %}
norm_done_{{ label }}:
{% endmacro %}
{% macro gather(n, label) %}
    {% for i in range(n) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD2 0 ;;
    ADDBI LRD4 8 ; ADDBI LRD2 8 ; INC LR6 8 ;;
    {% if not loop.last %}{{ normalize(label ~ '_' ~ i) }}{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    {% for n in range((out0_d2 + 254) // 255) %}INC LR1 {{ [255, out0_d2 - n * 255] | min }} ;;{% endfor %}
column:
    SET LR10 LR8 ; SET LR6 LR9 ; SET LR11 CR0 ;;
    {% if in0_d2 > 128 %}
    SET LR15 LR14 ; BLT.S LR6 LR14 first_page ;;
    DEC LR6 128 ; INC LR10 1 ;;
    SET LR15 CR0 ;;
    INC LR15 {{ in0_d2 - 128 }} ;;
first_page:
    {% else %}
    SET LR15 CR0 ;;
    INC LR15 {{ in0_d2 }} ;;
    {% endif %}
    SET LR4 {{ cr.src0 }} ; SET LR5 {{ cr.src1 }} ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    ADDB LRD4 LR6 ;;
group:
    SET LR2 {{ cr.src0 }} ; SET LR3 {{ cr.src1 }} ;;
    {% if (out0_d0 * out0_d1) % 128 %}
    ADD LR7 LR11 CR1 ;;
    BEQ LR7 {{ cr.width }} partial ;;
    {% endif %}
    {{ gather(16, 'full') }}
    B gathered ;;
    {% if (out0_d0 * out0_d1) % 128 %}
partial:
    {{ gather(((out0_d0 * out0_d1) % 128) // 8, 'part') }}
    {% endif %}
gathered:
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
    {% if (out0_d0 * out0_d1) % 128 %}
    ADD LR7 LR11 CR1 ;;
    BEQ LR7 {{ cr.width }} store_tail ;;
    {% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; B stored ;;
    {% if (out0_d0 * out0_d1) % 128 %}
store_tail:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
    {% endif %}
stored:
    INC LR11 1 ; INC LR12 1 ;;
    BEQ LR11 {{ cr.width }} column_end ;;
    {{ normalize('between') }}
    LD.MULT R0 LR10 {{ cr.in0 }} ; B group ;;
column_end:
    ADD LR8 LR8 {{ cr.stride_rows }} ; ADD LR9 LR9 {{ cr.stride_rem }} ; INC LR13 1 ;;
    BEQ LR13 LR1 finish ;;
    BLT.S LR9 {{ cr.in0_d2 }} column ;;
    SUB LR9 LR9 {{ cr.in0_d2 }} ; INC LR8 {{ (in0_d2 + 127) // 128 }} ; B column ;;
finish:
    HALT ;;

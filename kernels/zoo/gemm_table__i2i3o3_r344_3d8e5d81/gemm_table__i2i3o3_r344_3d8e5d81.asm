{# LR3/LR8 track the row and lane of the next input vector. #}
{% macro advance(label) %}
{% if m % 128 %}
    SET LR15 LR8 ; ADD LR8 LR8 LR13 ; ADD LR3 LR3 {{ cr.step }} ;;
    BLT.S LR8 LR14 {{ label }}_nowrap ;;
    DEC LR8 128 ; INC LR3 1 ;;
{{ label }}_nowrap:
{% endif %}
{% endmacro %}

{% macro chunk(count, label) %}
    LD.MULT R0 LR2 {{ cr.coeff }} ; INC LR2 1 ; SET LR6 CR0 ; SET LR12 CR0 ;;
    {% if count > 1 %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR15 LR8 ; DEC LR6 1 ; {% if count >= 3 %}INC LR12 {{ count - 3 }}{% else %}DEC LR12 1{% endif %} ;;
    {{ label }}_tap:
    {{ advance(label) }}
    MULT.RC.VE LR15 LR6 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR6 1 {% if not m % 128 %}; ADD LR3 LR3 {{ cr.step }}{% endif %}; BLT.S LR6 LR12 {{ label }}_tap ;;
    {% else %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; DEC LR6 1 ;;
    {% endif %}
    MULT.RC.VE LR15 LR6 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; SET LR15 LR8
{%- endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR4 CR0 ; SET LR9 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR2 CR0 ;;
    INC LR14 128 ; DEC LR1 1 ; DEC LR9 1 ;;
{% if m % 128 %}    INC LR13 {{ m % 128 }} ;;{% endif %}
{% for i in range(5) %}
    {% if i %}INC LR2 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR2 ;;
{% endfor %}

plane_row:
    SET LR5 CR0 ; LD.MULT R0 LR9 {{ cr.in1 }} ; INC LR9 1 ;;
copy_row:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR5 1 ;;
    BGE.S LR5 {{ cr.n }} gemm_row ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; INC LR9 1 ; B copy_row ;;

gemm_row:
    SET LR5 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
channel:
    SET LR10 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 5 ;;
component:
    LD.MULT R0 LR2 {{ cr.coeff }} ; INC LR2 1 ; SET LR3 LR7 ; SET LR8 LR4 ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if k > 128 %}; SET LR11 {{ cr.groups }}{% endif %} ;;
{% if k > 128 %}
group:
    {{ chunk(128, 'group') }} ;;
    {{ advance('group_end') }}
    DEC LR11 1 {% if not m % 128 %}; ADD LR3 LR3 {{ cr.step }}{% endif %}; BNE LR11 CR1 group ;;
{% endif %}
    {{ chunk((k - 1) % 128 + 1, 'tail') }} ;;
    DEC LR10 1 ; BNE LR10 CR1 component ;;
    ACTIVATE.QUANTIZE generic {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.n }} channel ;;
    ADD LR4 LR4 {{ cr.width }} ; BGE.S LR9 {{ cr.last_copy }} finish ;;
    BLT.S LR4 LR14 plane_row ;;
    SET LR4 CR0 ; INC LR7 1 ; B plane_row ;;
finish:
    HALT ;;

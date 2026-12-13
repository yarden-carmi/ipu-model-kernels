{# Read in0 in compact storage order. Its view maps [a,b,k] to
   a + A*b + A*B*k. LR8:LR9 walks the start of each k sequence. #}
{% macro store(mask) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{%- endmacro %}
{% macro group(tag, count, mask) %}
    SET LR6 {{ count }} ; SET LR5 LR15 ; SET LR2 LR8 ;;
    SET LR3 LR9 ;;
row_{{tag}}:
    LD.MULT R0 LR1 {{ cr.in1 }} ; SET LR4 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; DEC LR4 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; B gather_{{tag}} ;;
load_{{tag}}:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
gather_{{tag}}:
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ; INC LR4 1 ; DEC LR5 1 ; BLE.S LR5 CR1 next_b_{{tag}} ;;
{% if out0_d0 * out0_d1 % 128 %}
    ADD LR2 LR2 {{ cr.stride_rows }} ; ADD LR3 LR3 {{ cr.stride_lane }} ;;
    BLE.S LR3 LR13 row_check_{{tag}} ;;
    DEC LR3 128 ; INC LR2 1 ;;
{% else %}
    ADD LR2 LR2 {{ cr.stride_rows }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR4 LR13 gather_{{tag}} ;;
{% endif %}
row_check_{{tag}}:
    BLT.S LR4 LR13 load_{{tag}} ;;
    {{ store('CR15.L') }} ;;
    INC LR1 1 ; B row_{{tag}} ;;
next_b_{{tag}}:
    DEC LR6 1 ; SET LR5 LR15 {% if out0_d0 // 128 %}; INC LR8 {{ out0_d0 // 128 }}{% endif %} ;;
    {% if out0_d0 % 128 %}
    INC LR9 {{ out0_d0 % 128 }} ;;
    BLE.S LR9 LR13 b_ready_{{tag}} ;;
    DEC LR9 128 ; INC LR8 1 ;;
    {% endif %}
b_ready_{{tag}}:
    SET LR2 LR8 ; SET LR3 LR9 ; BLE.S LR6 CR0 end_{{tag}} ;;
    B row_check_{{tag}} ;;
end_{{tag}}:
    {{ store(mask) }} ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
batch:
    SET LR8 LR10 ; SET LR9 LR11 ; SET LR7 LR14 ;;
{% if out0_d1 >= 1024 %}
full_group:
    {{ group('full', cr.full_group, 'CR15.L') }}
    DEC LR7 1 ; BGT.S LR7 CR1 full_group ;;
{% endif %}
{% if out0_d1 % 1024 %}
    {{ group('partial', cr.partial, cr.tail ~ '.L') }}
    DEC LR1 1 ;;
    ADD LR7 LR1 {{ cr.pad_steps }} ;;
pad_rows:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; BLT.S LR1 LR7 pad_rows ;;
    INC LR1 1 ;;
{% endif %}
    DEC LR12 1 ; INC LR11 1 ; BLT.S LR11 LR13 batch_or_end ;;
    SET LR11 CR0 ; INC LR10 1 ;;
batch_or_end:
    BGT.S LR12 CR0 batch ;;
    HALT ;;

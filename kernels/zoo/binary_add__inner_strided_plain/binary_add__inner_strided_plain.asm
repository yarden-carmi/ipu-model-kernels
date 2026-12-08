{# Add the aligned second operand only after filling the output accumulator. #}
{% macro add_row(mask) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR11 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}

{% if out0_d0 * out0_d1 * out0_d2 <= in0_d1 * in0_d2 and step_lane and step_rows < 32768 %}
    SET LR7 CR0 ;;
    INC LR7 127 ;;
{% for i in range(24) %}
    ADD LR7 LR7 LR7 ;;
{% endfor %}
{% endif %}

{# The view's flat storage index is a + A*b + A*B*c. Each source
   plane is contiguous until its trailing pack padding. #}
plane:
    SET LR4 LR12 ; SET LR5 CR0 ;;
line:
    SET LR6 LR4 ; SET LR10 CR0 ; SET LR3 CR0 ;;
normalize:
    BLT.S LR6 {{ cr.source_plane }} seek ;;
    SUB LR6 LR6 {{ cr.source_plane }} ; ADD LR10 LR10 LR15 ; BEQ LR0 LR0 normalize ;;
seek:
    SET LR1 LR10 ; SET LR9 LR6 ;;
{% for i in range(in0_d2 // 255) %}
    INC LR0 255 ;;
{% endfor %}
{% if in0_d2 % 255 %}    INC LR0 {{ in0_d2 % 255 }} ;;{% endif %}
seek_width:
    BLT.S LR9 LR0 width_done ;;
    SUB LR9 LR9 LR0 ; INC LR1 {{ (in0_d2 + 127) // 128 }} ; BEQ LR0 LR0 seek_width ;;
width_done:
    SET LR6 LR9 ; SET LR0 CR0 ;; INC LR0 128 ;;
seek_row:
    BLT.S LR9 LR0 encode_lane ;;
    DEC LR9 128 ; INC LR1 1 ; BEQ LR0 LR0 seek_row ;;
encode_lane:
    SET LR0 CR0 ;;
{% for i in range(24) %}
    ADD LR9 LR9 LR9 ;;
{% endfor %}
gather_load:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
gather_compute:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR3 1 ; INC LR6 {{ (out0_d0 * out0_d1) % in0_d2 }} ;;
    ADD LR11 LR11 LR13 ;;
    BGE.S LR11 CR0 check_line ;;
    {{ add_row('CR15') }}
check_line:
    BGE.S LR3 {{ cr.out0_d2 }} next_line ;;
    INC LR1 {{ (((out0_d0 * out0_d1) // in0_d2) * (((in0_d2 + 127) // 128) * 128) + ((out0_d0 * out0_d1) % in0_d2)) // 128 }} ; ADD LR9 LR9 LR14 ;;
    BGE.S LR9 CR0 no_lane_carry ;;
    ADD LR9 LR9 LR8 ; INC LR1 1 ;;
no_lane_carry:
{% for i in range(in0_d2 // 255) %}
    INC LR0 255 ;;
{% endfor %}
{% if in0_d2 % 255 %}    INC LR0 {{ in0_d2 % 255 }} ;;{% endif %}
    BLT.S LR6 LR0 no_width_carry ;;
    SUB LR6 LR6 LR0 ;;
{% if in0_d2 % 128 %}
    SET LR0 CR0 ;; INC LR0 {{ 128 - in0_d2 % 128 }} ;;
{% for i in range(24) %}
    ADD LR0 LR0 LR0 ;;
{% endfor %}
    ADD LR9 LR9 LR0 ;;
    BGE.S LR9 CR0 no_width_carry ;;
    ADD LR9 LR9 LR8 ; INC LR1 1 ;;
{% endif %}
no_width_carry:
    SET LR0 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR0 LR0 gather_compute ;;
next_line:
    ADD LR4 LR4 {{ cr.out0_d0 }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.out0_d1 }} line ;;
{% if (out0_d1 * out0_d2) % 128 %}
    {{ add_row(cr.tail) }}
{% endif %}
{% if pad_rows %}
{% if out0_d0 * out0_d1 * out0_d2 <= in0_d1 * in0_d2 and step_lane and step_rows < 32768 %}
    SET LR7 CR0 ;;
{% for bit in range(31, -1, -1) %}
    ADD LR7 LR7 LR7 ;;
{% if (pad_rows // (2 ** bit)) % 2 %}
    INC LR7 1 ;;
{% endif %}
{% endfor %}
{% endif %}
    SET LR3 CR0 ;;
clear_padding:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 LR7 clear_padding ;;
{% endif %}
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.out0_d0 }} plane ;;
    HALT ;;

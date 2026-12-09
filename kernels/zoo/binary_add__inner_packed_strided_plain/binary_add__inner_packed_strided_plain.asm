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
    SET LR1 LR10 ; SET LR9 LR6 ; INC LR0 128 ;;
seek_row:
    BLT.S LR9 LR0 encode_lane ;;
    DEC LR9 128 ; INC LR1 1 ; BEQ LR0 LR0 seek_row ;;
encode_lane:
{% if out0_d0 * out0_d1 * out0_d2 <= in0_d1 * in0_d2 and step_lane and step_rows < 32768 %}
    SET LR0 CR0 ; ADD LR9 LR9 LR9 ; SET LR6 CR0 ;;
{% else %}
    SET LR0 CR0 ; ADD LR9 LR9 LR9 ;;
{% endif %}
{% for i in range(23) %}
    ADD LR9 LR9 LR9 ;;
{% endfor %}
gather_load:
{% if out0_d0 * out0_d1 * out0_d2 <= in0_d1 * in0_d2 and step_lane and step_rows < 32768 %}
{% for bit in range(6, -1, -1) %}
    ADD LR6 LR6 LR6 ;;
{% if ((128 - (source_step % 128)) // (2 ** bit)) % 2 %}
    INC LR6 1 ;;
{% endif %}
{% endfor %}
{% for i in range(24) %}
    ADD LR6 LR6 LR6 ;;
{% endfor %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% endif %}
gather_compute:
{% if out0_d2 % 128 == 0 and out0_d0 * out0_d1 * out0_d2 <= in0_d1 * in0_d2 and step_lane and step_rows < 32768 %}
{# Consecutive view elements can come from different source rows, so each
   source row is loaded before advancing its single selected lane. #}
{% for i in range(32) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR1 {{ step_rows }} ; BGE.S LR9 LR6 carry_{{ i }} ;;
    ADD LR9 LR9 LR14 ; ADDBI LRD10 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR0 LR0 fast_{{ i }} ;;
carry_{{ i }}:
    ADD LR9 LR9 LR14 ; ADDBI LRD10 1 ; INC LR1 1 ;;
    ADD LR9 LR9 LR8 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
fast_{{ i }}:
{% endfor %}
    INC LR3 32 ;;
    BLT.S LR3 {{ cr.out0_d2 }} chunk_check ;;
    {{ add_row('CR15') }}
    BEQ LR0 LR0 next_line ;;
chunk_check:
    BGE.S LR11 CR0 gather_compute ;;
    {{ add_row('CR15') }}
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR0 LR0 gather_compute ;;
{% else %}
{% if out0_d0 * out0_d1 * out0_d2 <= in0_d1 * in0_d2 and step_lane and step_rows < 32768 %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR3 1 ; INC LR1 {{ step_rows }} ; BLT.S LR11 LR7 fast_check ;;
    {{ add_row('CR15') }}
{% if out0_d2 % 128 == 0 %}
    BGE.S LR3 {{ cr.out0_d2 }} next_line ;;
{% endif %}
    SUB LR11 LR11 LR13 ;;
fast_check:
{% if out0_d2 % 128 != 0 %}
    BGE.S LR3 {{ cr.out0_d2 }} next_line ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR11 LR11 LR13 ; ADD LR9 LR9 LR14 ; BLT.S LR9 LR6 gather_compute ;;
    ADD LR9 LR9 LR8 ; INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR0 LR0 gather_compute ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR3 1 ; ADD LR6 LR6 {{ cr.source_step }} ;;
    ADD LR11 LR11 LR13 ;;
    BGE.S LR11 CR0 check_line ;;
    {{ add_row('CR15') }}
check_line:
    BGE.S LR3 {{ cr.out0_d2 }} next_line ;;
{% if out0_d0 * out0_d1 * out0_d2 > in0_d1 * in0_d2 %}
    BGE.S LR6 {{ cr.source_plane }} normalize ;;
{% endif %}
{% for i in range(step_rows // 32768) %}
    INC LR1 32768 ;;
{% endfor %}
{% if step_rows or step_lane %}
    {% if step_rows %}INC LR1 {{ step_rows % 32768 }}{% endif %}{% if step_rows and step_lane %} ; {% endif %}{% if step_lane %}ADD LR9 LR9 LR14{% endif %} ;;
{% endif %}
{% if step_lane %}
    BGE.S LR9 CR0 prefetch_gather ;;
    ADD LR9 LR9 LR8 ; INC LR1 1 ;;
{% endif %}
prefetch_gather:
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ LR0 LR0 gather_compute ;;
{% endif %}
{% endif %}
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
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR3 1 ;;
    INC LR2 1 ; BLT.S LR3 LR7 clear_padding ;;
{% endif %}
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.out0_d0 }} plane ;;
    HALT ;;

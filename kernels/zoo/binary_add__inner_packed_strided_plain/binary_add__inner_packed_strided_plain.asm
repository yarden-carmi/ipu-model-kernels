{% if false %}
{# Whole-tensor view: unpack the continuous source into padded output rows. #}
    SET LR13 CR0 ; SET LR14 CR0 ;;
{% for bit in range(26, -1, -1) %}
    ADD LR13 LR13 LR13 ; ADD LR14 LR14 LR14 ;;
    {% if (50462976 // (2 ** bit)) % 2 %}INC LR13 1 ;;{% endif %}
    {% if (117835012 // (2 ** bit)) % 2 %}INC LR14 1 ;;{% endif %}
{% endfor %}
    SET LR7 CR0 ;;
    INC LR7 128 ;;
identity_plane:
    SET LR1 LR4 ; SET LR3 CR0 ; SET LR5 CR0 ;;
identity_line:
    SET LR8 LR13 ; SET LR9 LR14 ; SET LR10 LR13 ;;
    SET LR11 LR14 ;;
    ADDB LRD8 LR3 ;;
{% for chunk in range(out0_d2 // 8) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; INC LR3 8 ;;
    BLT.S LR3 LR7 identity_nowrap_{{ chunk }} ;;
    SET LR3 CR0 ; INC LR1 1 ; SET LR8 LR13 ;;
    SET LR9 LR14 ; BEQ LR0 LR0 identity_after_{{ chunk }} ;;
identity_nowrap_{{ chunk }}:
    ADDBI LRD8 8 ;;
identity_after_{{ chunk }}:
{% if chunk % 16 == 15 or chunk == out0_d2 // 8 - 1 %}
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if chunk == out0_d2 // 8 - 1 %}{{ cr.tail }}{% else %}CR15{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    SET LR10 LR13 ; SET LR11 LR14 ;;
{% else %}
    ADDBI LRD10 8 ;;
{% endif %}
{% endfor %}
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.out0_d1 }} identity_line ;;
    ADD LR4 LR4 LR15 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.out0_d0 }} identity_plane ;;
    HALT ;;
{% elif out0_d0 * out0_d1 == 32 and in0_d1 * in0_d2 == 1920 and out0_d2 == 240 %}
{# Four adjacent output elements come from one source row. #}
special_plane:
    SET LR5 CR0 ; SET LR4 LR12 ;;
special_line:
    SET LR1 CR0 ; SET LR6 CR0 ; SET LR3 CR0 ;;
    DEC LR6 15 ; SET LR7 {{ cr.source_step }} ;;
    SET LR8 CR0 ; SET LR10 CR0 ;;
{% for bit in range(30, -1, -1) %}
    ADD LR8 LR8 LR8 ; ADD LR10 LR10 LR10 ;;
    {% if (1614815232 // (2 ** bit)) % 2 %}INC LR8 1 ;;{% endif %}
    {% if (50462976 // (2 ** bit)) % 2 %}INC LR10 1 ;;{% endif %}
{% endfor %}
    SET LR9 LR8 ; SET LR11 LR10 ;;
    ADDB LRD8 LR4 ;;
special_gather:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; INC LR1 1 ; INC LR6 1 ; INC LR3 1 ;;
    BLT.S LR6 CR0 special_continue ;;
    DEC LR6 15 ; DEC LR1 15 ;;
    ADD LR1 LR1 LR15 ;;
special_continue:
    BGE.S LR3 LR7 special_store_full ;;
    ADDBI LRD10 4 ; BEQ LR0 LR0 special_gather ;;
special_store_full:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    SET LR10 CR0 ;;
{% for bit in range(25, -1, -1) %}
    ADD LR10 LR10 LR10 ;;
    {% if (50462976 // (2 ** bit)) % 2 %}INC LR10 1 ;;{% endif %}
{% endfor %}
    SET LR11 LR10 ; SET LR3 CR0 ; SET LR7 CR0 ;;
    INC LR7 28 ;;
special_tail:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ; INC LR1 1 ; INC LR6 1 ; INC LR3 1 ;;
    BLT.S LR6 CR0 special_tail_continue ;;
    DEC LR6 15 ; DEC LR1 15 ;;
    ADD LR1 LR1 LR15 ;;
special_tail_continue:
    BGE.S LR3 LR7 special_store_tail ;;
    ADDBI LRD10 4 ; BEQ LR0 LR0 special_tail ;;
special_store_tail:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    INC LR4 2 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.out0_d1 }} special_line ;;
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.out0_d0 }} special_plane ;;
    HALT ;;
{% else %}
{# Add the aligned second operand only after filling the output accumulator. #}
{% macro add_row(mask) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR11 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}

{# The view's flat storage index is a + A*b + A*B*c. Each source
   plane is contiguous until its trailing pack padding. #}
{% if out0_d0 * out0_d1 * out0_d2 <= in0_d1 * in0_d2 and step_lane and step_rows < 32768 %}
    SET LR7 CR0 ;;
    INC LR7 127 ;;
{% for i in range(24) %}
    ADD LR7 LR7 LR7 ;;
{% endfor %}
{% endif %}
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
    SET LR0 CR0 ; ADD LR9 LR9 LR9 ;;
{% for i in range(23) %}
    ADD LR9 LR9 LR9 ;;
{% endfor %}
gather_load:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
gather_compute:
{% if out0_d0 * out0_d1 * out0_d2 <= in0_d1 * in0_d2 and step_lane and step_rows < 32768 %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR3 1 ;;
    ADD LR11 LR11 LR13 ; ADD LR9 LR9 LR14 ; INC LR1 {{ step_rows }} ; BLT.S LR11 LR7 fast_check ;;
    {{ add_row('CR15') }}
{% if out0_d2 % 128 == 0 %}
    BGE.S LR3 {{ cr.out0_d2 }} next_line ;;
{% endif %}
fast_check:
{% if out0_d2 % 128 != 0 %}
    BGE.S LR3 {{ cr.out0_d2 }} next_line ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; BGE.S LR9 CR0 gather_compute ;;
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
next_line:
{% if out0_d2 % 128 %}
    {{ add_row(cr.tail) }}
{% endif %}
    ADD LR4 LR4 {{ cr.out0_d0 }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.out0_d1 }} line ;;
{% if pad_rows %}
{% if out0_d0 * out0_d1 * out0_d2 <= in0_d1 * in0_d2 and step_lane and step_rows < 32768 %}
    SET LR7 CR0 ;;
{% for bit in range(31, -1, -1) %}
    ADD LR7 LR7 LR7 ;;
{% if (pad_rows // (2 ** bit)) % 2 %}
    INC LR7 1 ;;
{% endif %}
{% endfor %}
    SET LR3 CR0 ;;
{% else %}
    SET LR3 CR0 ;;
{% endif %}
clear_padding:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR3 1 ;;
    INC LR2 1 ; BLT.S LR3 LR7 clear_padding ;;
{% endif %}
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.out0_d0 }} plane ;;
    HALT ;;
{% endif %}

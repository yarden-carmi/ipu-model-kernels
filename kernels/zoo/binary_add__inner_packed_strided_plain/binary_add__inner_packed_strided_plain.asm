{% if false %}
{% set stride = out0_d1 %}
{% set group = 4 if stride % 4 == 0 else 2 %}
{% set phases = 128 // group %}
{% set step = (stride % 128) // group %}
// The view is a transpose of a flat plane.  Each phase has a fixed
// carry in the 1500-word source stride; its low two lane bits are invariant.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR6 128 ;;
    DEC LR6 1 ; INC LR8 128 ; INC LR13 {{ out0_d2 // 128 }} ;;
fast_row:
    SET LR10 LR4 ; SET LR9 LR5 ; SET LR12 CR0 ;;
fast_chunk:
    SET LR2 CR0 ; SET LR11 CR0 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    INC LR11 {{ group }} ;;
    // LR10 points to the row after the one currently in R0.
{% for block in range(phases // 32) %}{% for i in range(32) %}
    {% set p = block * 32 + i %}
    {% if p != phases - 1 %}
    INC LR11 {{ group }} ; BLT.S LR9 LR11 fast_enter_{{ p }} ;;
    {% else %}
    B fast_enter_{{ p }} ;;
    {% endif %}
{% endfor %}{% endfor %}
{% for block in range(phases // 32) %}{% for i in range(32) %}
{% set p = block * 32 + i %}
fast_enter_{{ p }}:
    INC LR10 {{ stride // 128 + (p * group + stride % 128) // 128 }} ; B fast_phase_{{ p }} ;;
{% endfor %}{% endfor %}
{% for block in range(phases // 32) %}{% for i in range(32) %}
    {% set p = ((block * 32 + i) * step) % phases %}
fast_phase_{{ p }}:
    {% set nxt = (p * group + stride % 128) % 128 %}
    {% set delta = nxt - p * group %}
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR10 {{ stride // 128 + (nxt + stride % 128) // 128 }} ; {% if delta > 0 %}INC LR9 {{ delta }} ;{% elif delta < 0 %}DEC LR9 {{ -delta }} ;{% endif %} INC LR2 1 ; BEQ LR2 LR6 fast_flush ;;
{% endfor %}{% endfor %}
    B fast_phase_0 ;;
fast_flush:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR12 1 ;;
    BLT.S LR12 LR13 fast_chunk ;;
    INC LR5 1 ; BLT.S LR5 LR8 fast_next ;;
    SET LR5 CR0 ; INC LR4 1 ;;
fast_next:
    INC LR14 1 ; BLT.S LR14 {{ cr.dims }}.H fast_row ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
    ADD LR8 LR13 LR13 ;;
    SET LR6 LR13 ;;
    DEC LR6 1 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR14 ; SET LR15 {{ cr.dims }}.H ;;
origin:
    BLT.S LR5 {{ cr.span }}.L row ;;
    SUB LR5 LR5 {{ cr.span }}.L ; INC LR4 1 ; B origin ;;
row:
    SET LR7 LR5 ; SET LR12 {{ cr.outwidth }}.L ;;
    SET LR9 LR4 ; SET LR10 LR7 ;;
initial_index:
    BEQ LR9 CR0 initial_divide ;;
    ADD LR10 LR10 {{ cr.span }}.L ; DEC LR9 1 ; B initial_index ;;
initial_divide:
    SET LR9 LR10 ; SET LR10 CR0 ;;
initial_chunk:
    BLT.S LR9 LR13 chunk ;;
    INC LR10 1 ; DEC LR9 128 ; B initial_chunk ;;
chunk:
    SET LR11 LR13 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
gather:
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ; ADD LR10 LR10 {{ cr.linear_step }}.L ; DEC LR12 1 ; BLT.S LR9 {{ cr.wrap_step }}.L no_wrap ;;
    DEC LR9 {{ 128 - (out0_d0 * out0_d1) % 128 }} ; INC LR10 1 ; B normalized ;;
no_wrap:
    ADD LR9 LR9 {{ cr.linear_step }}.H ;;
normalized:
    BNE LR2 LR6 advance ; INC LR2 1 ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR3 1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
advance:
    LD.MULT R0 LR10 {{ cr.in0 }} ; BNE LR12 CR0 gather ;;
end_row:
    BEQ LR2 CR0 next_row ;;
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR3 1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
next_row:
    DEC LR15 1 ; ADD LR5 LR5 {{ cr.dims }}.L ;;
    BNE LR15 CR0 origin ;;
    SET LR10 {{ cr.outwidth }}.H ;;
pad:
    BEQ LR10 CR0 padded ;;
    ACTIVATE.QUANTIZE identity CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; DEC LR10 1 ; B pad ;;
padded:
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.dims }}.L batch ;;
    HALT ;;
{% endif %}

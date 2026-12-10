{% set W = in0_d3 %}
{% set K = 128 // W %}
{% set per = (in0_d2 + K - 1) // K %}
{% set tail_items = in0_d2 - (per - 1) * K %}
{% set planes = in0_d0 * in0_d1 %}
{% set slotregs = ['LR0', 'LR12', 'LR13', 'LR14'] %}
{% set rcregs = ['LR6', 'LR7', 'LR8', 'LR9'] %}
{% set ns = namespace(aligned=true) %}
{% for j in range(1, K) %}
{% set rc = ((j % 4) * 128 - j * W) % 512 %}
{% set d16 = rc % 16 %}
{% set dist = d16 if d16 <= 8 else 16 - d16 %}
{% if dist > 3 %}{% set ns.aligned = false %}{% endif %}
{% endfor %}
{% set fast = ns.aligned and K <= 4 %}
{% set fullds = cr.ds_pair ~ '.H' %}
{% set tailds = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}

{% macro items(m, ds, ctrl, tag, aligned) %}
{% for j in range(m) %}
{% if aligned %}
{% set slotreg = slotregs[j % 4] %}
{% set nextreg = slotregs[(j + 1) % 4] %}
{% if j == 0 %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.buf }} {{ slotregs[1] }} ;;
{% else %}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} {{ slotreg }} ; INC LR1 1 ; SET LR6 {{ slotreg }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.buf }} {{ nextreg }} ; DEC LR6 {{ j * W }} ;;
{% endif %}
    MULT.RC.VE LR6 {{ cr.fp_top }} 0 LR0 {{ fullds }} {{ qi }} ; ACC.{{ 'ADD.FIRST' if j == 0 else 'ADD' }} ;;
{% if j == m - 1 %}
    MULT.RC.VE LR6 {{ cr.fp_base }} 0 LR0 {{ fullds }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if ctrl %}; {{ ctrl }}{% endif %} ;;
{% else %}
    MULT.RC.VE LR6 {{ cr.fp_base }} 0 LR0 {{ fullds }} {{ qi }} ; ACC.SUB ;;
{% endif %}
{% else %}
{% if j == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ fullds }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ fullds }} {{ qi }} ; ACC.SUB ;;
{% else %}
    ACTIVATE.QUANTIZE identity {{ fullds }} {{ cr.qf_out0 }}.L {{ cr.buf2 }} LR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ fullds }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ fullds }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ fullds }} {{ cr.qf_out0 }}.L {{ cr.buf }} LR0 ; LD.MULT R0 LR0 {{ cr.buf }} ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
    ADDBI LRD6 0 ; ADDBI LRD8 {{ j * W }} ; SET LR5 CR0 ;;
lane_{{ tag }}_{{ j }}:
    MULT.VE LR0 CR1 0 LR0 {{ fullds }} {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADDBI LRD6 1 ; ADDBI LRD8 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.width_m1 }} lane_{{ tag }}_{{ j }} ;;
    LD.MULT R0 LR0 {{ cr.buf2 }} ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 {{ j * W - 1 }} ; SET LR5 CR0 ;;
    ADDBI LRD6 0 ; ADDBI LRD8 0 ;;
restore_{{ tag }}_{{ j }}:
    MULT.VE LR0 CR1 0 LR0 {{ fullds }} {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; ADDBI LRD6 1 ; ADDBI LRD8 1 ; INC LR5 1 ; BLT.S LR5 LR10 restore_{{ tag }}_{{ j }} ;;
{% endif %}
{% endif %}
{% endfor %}
{% if not aligned %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 {% if ctrl %}; {{ ctrl }}{% endif %} ;;
{% endif %}
{% endmacro %}

{% macro items_fast(m, ds, ctrl, loadnext) %}
{% for j in range(m) %}
{% set last = (j == m - 1) %}
{% set nextj = 0 if last else j + 1 %}
{% set hasload = (not last) or loadnext %}
    MULT.RC.VV {{ rcregs[j] }} R0 0 LR0 {{ fullds }} {{ qi }} ; ACC.{{ 'ADD.FIRST' if j == 0 else 'ADD' }}{% if hasload %} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} {{ slotregs[nextj] }} ; INC LR1 1{% endif %}{% if last %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1{% if ctrl %} ; {{ ctrl }}{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
    DEC LR2 1 ;;
    SET LR3 CR0 ;;
{% if ns.aligned %}
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    INC LR13 128 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    INC LR14 128 ;;
    INC LR14 128 ;;
{% if fast %}
    INC LR3 1 ;;
    SET LR6 CR0 ;;
{% for r in range(1, K) %}
    SET {{ rcregs[r] }} CR0 ;;
{% for t in range(r) %}
    INC {{ rcregs[r] }} 128 ;;
{% endfor %}
    DEC {{ rcregs[r] }} {{ r * W }} ;;
{% endfor %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR5 ; INC LR5 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ fullds }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ fullds }} {{ qi }} {{ cr.buf }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.buf }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ fullds }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ fullds }} {{ qi }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ fullds }} {{ qi }} {{ cr.buf }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.buf }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% if planes > 1 %}
plane_loop:
    SET LR4 CR0 ;;
{% if per > 1 %}
full_loop:
    {{ items_fast(K, fullds, 'INC LR4 1 ; BLT.S LR4 ' ~ cr.full_bound ~ ' full_loop', true) }}
{% endif %}
    {{ items_fast(tail_items, tailds, '', true) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes_m1 }} plane_loop ;;
{% endif %}
{% if per > 1 %}
    SET LR4 CR0 ;;
full_loop_final:
    {{ items_fast(K, fullds, 'INC LR4 1 ; BLT.S LR4 ' ~ cr.full_bound ~ ' full_loop_final', true) }}
{% endif %}
    {{ items_fast(tail_items, tailds, '', false) }}
    HALT ;;
{% else %}
    MULT.VE LR0 CR0 0 LR0 {{ fullds }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ fullds }} {{ qi }} {{ cr.buf }} LR0 ;;
plane_loop:
    SET LR4 CR0 ;;
{% if per > 1 %}
full_loop:
    {{ items(K, fullds, 'INC LR4 1 ; BLT.S LR4 ' ~ cr.full_bound ~ ' full_loop', 'full', ns.aligned) }}
{% endif %}
    {{ items(tail_items, tailds, '', 'tail', ns.aligned) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes_m1 }} plane_loop ;;
    HALT ;;
{% endif %}
{% else %}
plane_loop:
    SET LR4 CR0 ;;
{% if per > 1 %}
full_loop:
    {{ items(K, fullds, 'INC LR4 1 ; BLT.S LR4 ' ~ cr.full_bound ~ ' full_loop', 'full', ns.aligned) }}
{% endif %}
    {{ items(tail_items, tailds, '', 'tail', ns.aligned) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.planes_m1 }} plane_loop ;;
    HALT ;;
{% endif %}

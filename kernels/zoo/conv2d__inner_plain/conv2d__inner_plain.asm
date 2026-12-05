{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set width = cr.full ~ '.H' %}
{% macro offset(reg, n) %}
 {% for i in range(0, n, 255) %}
 INC {{ reg }} {{ [255, n-i]|min }} ;;
 {% endfor %}
{% endmacro %}
{% macro clear() %}
 MULT.RC.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;
{% endmacro %}
{% macro parity(src) %}
 {{ clear() }} ;;
 MULT.RC.VE {{ src }} CR1 0 LR0 {{ full }} {{ qi }} ; ACC.STRIDE 64 on off LR0 ;;
 ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.parity }} LR1 ;;
 INC LR1 1 ;;
{% endmacro %}
{% macro patch(x) %}
 {% if out0_d3 == 8 %}
 {{ clear() }} SET LR8 {{ cr.idxlo }} ; SET LR9 {{ cr.idxhi }} ;;
 SET LR10 {{ cr.idxlo }} ; SET LR11 {{ cr.idxhi }} ;;
 SET LR12 CR0 ;;
 {{ offset('LR12', 1+x*pack) }}
 LD.MULT R0 LR12 {{ cr.masks }} ;;
 {% for slot in range(pack) %}
 SET LR12 LR5 ; SET LR4 LR7 ;;
 {% if slot %}INC LR12 {{ slot * stride }} ; INC LR4 {{ slot * stride }} ;;{% endif %}
 BLT.S LR12 CR0 skip_{{ x }}_{{ slot }} ;;
 BGE.S LR12 {{ cr.in0_d2 }} skip_{{ x }}_{{ slot }} ;;
 {% if stride == 2 %}
 ADD LR4 LR4 LR4 ;;
 {% if x != 1 %}INC LR4 1 ;;{% endif %}
 LD.MULT.CYCLIC LR4 {{ cr.parity }} LR13 ;;
 {% else %}
 LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR13 ;;
 {% endif %}
 SET LR4 LR13 ;;
 {% set shift = x - 1 if stride == 1 else (-1 if x == 0 else 0) %}
 {% if shift %}{{ 'INC' if shift > 0 else 'DEC' }} LR4 1 ;;{% endif %}
 MULT.RC.VV LR4 R0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD10 LRD8 0 ;;
 skip_{{ x }}_{{ slot }}:
 {% if not loop.last %}ADDBI LRD8 8 ;;{% endif %}
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ width }} {{ qi }} {{ cr.patches }} LR1 ;;
 INC LR1 1 ;;
 {% else %}
 {{ clear() }} SET LR9 LR5 ; SET LR10 LR7 ; SET LR11 LR13 ;;
 SET LR12 CR0 ;;
 {{ offset('LR12', 1+x*pack) }}
 {% set shift = x - 1 if stride == 1 else (-1 if x == 0 else 0) %}
 {% if shift %}{{ 'INC' if shift > 0 else 'DEC' }} LR11 1 ;;{% endif %}
 {% for slot in range(pack) %}
 LD.MULT R0 LR12 {{ cr.masks }} ; BLT.S LR9 CR0 next_slot_{{ x }}_{{ slot }} ;;
 BGE.S LR9 {{ cr.in0_d2 }} next_slot_{{ x }}_{{ slot }} ;;
 {% if stride == 2 %}
 ADD LR8 LR10 LR10 ;;
 {% if x != 1 %}INC LR8 1 ;;{% endif %}
 LD.MULT.CYCLIC LR8 {{ cr.parity }} LR13 ;;
 {% else %}
 LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR13 ;;
 {% endif %}
 MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
 next_slot_{{ x }}_{{ slot }}:
 {% if not loop.last %}
 INC LR12 1 ; INC LR9 {{ stride }} ; DEC LR11 {{ out0_d3 }} ;;
 INC LR10 {{ stride }} ;;
 {% endif %}
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ width }} {{ qi }} {{ cr.patches }} LR1 ;;
 INC LR1 1 ;;
 {% endif %}
{% endmacro %}
{% macro reduce_panel(count, tag, limit) %}
 LD.MULT R0 LR5 {{ cr.weights }} ; SET LR7 CR0 ;;
 LD.MULT.CYCLIC LR4 {{ cr.patches }} LR13 ; INC LR5 1 ; DEC LR7 1 ;;
 {% if count > 1 %}
 mac_{{ tag }}:
 MULT.RC.VE LR13 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.patches }} LR13 ; BLT.S LR7 {{ limit }} mac_{{ tag }} ;;
 {% endif %}
 MULT.RC.VE LR13 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ;;
{% endmacro %}
{% macro fast_patch(x) %}
 SET LR11 LR13 ; SET LR12 CR0 ;;
 INC LR12 {{ x + 1 }} {% if x != 1 %}; {{ 'DEC' if x == 0 else 'INC' }} LR11 1{% endif %} ;;
 LD.MULT R0 LR12 {{ cr.masks }} ;;
 MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ width }} {{ qi }} {{ cr.patches }} LR1 ;;
 INC LR1 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR13 CR0 ; SET LR1 CR0 ;;
 SET LR2 CR0 ; SET LR3 CR0 ; INC LR13 128 ;;
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR0 ;;
{% if stride == 2 %}
 SET LR4 LR13 ;;
 INC LR4 1 ;;
 parity_row:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR13 ;;
 {{ parity('LR13') }}
 {{ parity('LR4') }}
 INC LR2 1 ;;
 BLT.S LR2 LR14 parity_row ;;
 SET LR2 CR0 ;;
{% endif %}
 SET LR14 CR0 ;;
 {{ offset('LR14', out0_d2 * stride) }}
 tile:
 SET LR1 CR0 ; SET LR5 LR2 ;;
 DEC LR5 1 ;;
 ky:
 SET LR7 LR5 ; SET LR6 CR0 ;;
 {% if pack == 2 and stride == 1 and out0_d3 == 64 %}
 SET LR8 LR13 ; SET LR11 LR5 ; SET LR12 LR7 ;;
 INC LR8 128 ; INC LR11 1 ; INC LR12 1 ;;
 BLT.S LR5 CR0 packed_first_zero ;;
 BGE.S LR5 {{ cr.in0_d2 }} packed_first_zero ;;
 LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR13 ; B packed_first_ready ;;
 packed_first_zero:
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR13 ;;
 packed_first_ready:
 BGE.S LR11 {{ cr.in0_d2 }} packed_second_zero ;;
 LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR8 ; B packed_second_ready ;;
 packed_second_zero:
 LD.MULT.CYCLIC LR0 {{ cr.masks }} LR8 ;;
 packed_second_ready:
 DEC LR1 1 ;;
 packed_channel:
 SET LR9 LR13 ; SET LR11 LR8 ; SET LR10 CR0 ;;
 DEC LR9 2 ; DEC LR11 66 ;;
 {% for x in range(3) %}
 LD.MULT R0 LR10 {{ cr.masks }} ; INC LR10 1 ;;
 MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR9 1 ; LD.MULT R0 LR10 {{ cr.masks }} ; INC LR10 1 ;;
 MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ width }} {{ qi }} {{ cr.patches }} LR1 ; INC LR11 1 ; INC LR1 1 ;;
 {% endfor %}
 INC LR6 1 ; ADD LR7 LR7 {{ cr.in0_d2 }} ; ADD LR12 LR12 {{ cr.in0_d2 }} ;;
 BGE.S LR6 {{ cr.in0_d1 }} packed_done ;;
 BLT.S LR5 CR0 packed_next_first ;;
 BGE.S LR5 {{ cr.in0_d2 }} packed_next_first ;;
 LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR13 ;;
 packed_next_first:
 SET LR11 LR5 ;;
 INC LR11 1 ;;
 BGE.S LR11 {{ cr.in0_d2 }} packed_next_second ;;
 LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR8 ;;
 packed_next_second:
 B packed_channel ;;
 packed_done:
 INC LR1 1 ;;
 {% elif pack == 1 and stride == 1 %}
 BLT.S LR5 CR0 zero_channel ;;
 BGE.S LR5 {{ cr.in0_d2 }} zero_channel ;;
 {% if out0_d3 == 128 %}
 SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
 INC LR8 1 ; INC LR9 2 ; INC LR10 3 ;;
 SET LR11 LR13 ; SET LR12 LR13 ; INC LR6 1 ;;
 DEC LR11 1 ; INC LR12 1 ; DEC LR1 1 ;;
 LD.MULT R0 LR8 {{ cr.masks }} ;;
 fast_channel:
 LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR13 ;;
 MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ width }} {{ qi }} {{ cr.patches }} LR1 ; INC LR1 1 ; LD.MULT R0 LR9 {{ cr.masks }} ;;
 MULT.RC.VV LR13 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ width }} {{ qi }} {{ cr.patches }} LR1 ; INC LR1 1 ; LD.MULT R0 LR10 {{ cr.masks }} ;;
 MULT.RC.VV LR12 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ width }} {{ qi }} {{ cr.patches }} LR1 ; INC LR1 1 ; INC LR6 1 ; ADD LR7 LR7 {{ cr.in0_d2 }} ; LD.MULT R0 LR8 {{ cr.masks }} ; BLT.S LR6 {{ cr.in0_d1 }} fast_channel ;;
 INC LR1 1 ;;
 {% else %}
 fast_channel:
 LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR13 ;;
 {% for x in range(3) %}{{ fast_patch(x) }}{% endfor %}
 INC LR6 1 ; ADD LR7 LR7 {{ cr.in0_d2 }} ;;
 BLT.S LR6 {{ cr.in0_d1 }} fast_channel ;;
 {% endif %}
 B next_ky ;;
 zero_channel:
 {{ clear() }} ;;
 {% for x in range(3) %}
 ACTIVATE.QUANTIZE identity {{ width }} {{ qi }} {{ cr.patches }} LR1 ;;
 INC LR1 1 ;;
 {% endfor %}
 INC LR6 1 ;;
 BLT.S LR6 {{ cr.in0_d1 }} zero_channel ;;
 next_ky:
 {% else %}
 channel:
 {% for x in range(3) %}{{ patch(x) }}{% endfor %}
 INC LR6 1 ; ADD LR7 LR7 {{ cr.in0_d2 }} ;;
 BLT.S LR6 {{ cr.in0_d1 }} channel ;;
 {% endif %}
 INC LR5 1 ; SET LR8 LR2 ;;
 INC LR8 2 ;;
 BLT.S LR5 LR8 ky ;;
 {% set tail = 9 * in0_d1 % 128 %}
 SET LR5 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
 INC LR8 125 ; SET LR10 LR3 ;;
 {% if tail > 3 %}INC LR9 {{ tail - 3 }} ;;{% endif %}
 {% if tail == 2 %}DEC LR9 1 ;;{% endif %}
 {% if panels %}SET LR12 CR0 ;; INC LR12 {{ panels }} ;;{% endif %}
 output_channel:
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
 {% if panels %}
 panel:
 {{ reduce_panel(128, 'full', 'LR8') }}
 INC LR6 1 ;;
 BLT.S LR6 LR12 panel ;;
 {% endif %}
 {% if tail %}{{ reduce_panel(tail, 'tail', 'LR9') }}{% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ width }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
 ADD LR10 LR10 LR15 ;;
 BLT.S LR5 {{ cr.weight_rows }} output_channel ;;
 INC LR3 1 ;;
 {{ offset('LR2', pack*stride) }}
 BLT.S LR2 LR14 tile ;;
 HALT ;;

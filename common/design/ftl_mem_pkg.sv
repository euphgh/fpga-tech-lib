// Shared public configuration types for FTL memory primitives.
// See docs/memory.md for initialization and resource contracts.

package ftl_mem_pkg;
    typedef enum int unsigned {
        INIT_NONE,
        INIT_ZERO,
        INIT_FILE
    } mem_init_mode_e;

    typedef enum int unsigned {
        MEM_AUTO,
        MEM_BLOCK,
        MEM_DISTRIBUTED
    } mem_resource_e;
endpackage

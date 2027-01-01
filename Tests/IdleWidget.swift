import Darwin

// A separate, inert executable lets the recovery test replace a running bundle.
@main
struct IdleWidget {
    static func main() {
        sleep(30)
    }
}
